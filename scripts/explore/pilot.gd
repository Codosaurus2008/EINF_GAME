class_name Pilot
extends Node
## (Dec 24) Everything you do with your capsule, seen with your own eyes: walk up, open the door by
## hand, climb in, sit in the cockpit with its working switches, count down,
## launch, land. The cockpit itself is in cockpit.gd, the pictures on its screens in cockpit_hud.gd.

const DESCENT_FROM := 95.0
const CLIMB_T := 7.6             # seconds until the engine stops

var es: ExploreScreen
var cap: Capsule
var ck: Cockpit
var inside := false
var film := false                # the landing is being recorded (tools/film.gd moves the capsule)
var quick := false               # tests: no scenes, straight in and out
var phase := "ground"            # descent, ground, count, ascent, drift
var pt := 0.0
var seq := ""                    # "in", "out"
var st := 0.0
var step := 0
var cam_a := Transform3D()
var from_p := Vector3.ZERO
var out_spot := Vector3.ZERO
var tilt := 0.0
var roll := 0.0
var heat := 0.0
var frost := 0.0
var dust := 0.0
var spd := 0.0
var last_alt := 0.0
var dest := -1                   # -1 = the ship, else the number of a planet
var msg := ""
var msg_t := 0.0
var msg_hot := false
var after_out := Callable()      # what happens once you stand outside
var talk_i := 0
var hud_t := 0.0
var buzz_t := 0.0
var s_cabin: AudioStreamPlayer
var s_rocket: AudioStreamPlayer
var veil: ColorRect

## What the ship says when you call it: a hint from the game first, then one of these
const TALK := {
	"pebble": ["Pebble has no air and no water, pilot. If you see grass, call a doctor.", "I counted the craters. Then a meteor fell and I had to start again.", "Quiet down there? That is because there is no air to carry the sound."],
	"glacia": ["Do not lick the capsule. We have talked about this.", "Everything that is blue down there is ice. Everything that is white is also ice.", "The heater is set to 'penguin'."],
	"mycelia": ["If a mushroom moves, it is not a mushroom.", "The bats come out of the caves when the air gets thick. They are after your lamp.", "Kevin the cactus says the fungi are 'not real plants'. He is right."],
	"aquora": ["When the sea walks away from the beach, do not follow it.", "It rained fish last week. The cook was delighted.", "Capybaras are the only taxis on Aquora. Tip them with grass."],
	"verdis": ["The boars were here first. They will tell you.", "If the ground starts drumming, get behind a big tree.", "I have named every tree. It took a while. The tall one is Susan."],
	"ferrum": ["The floor is lava. This time it is not a game.", "Smell anything burning? Good. Everything is normal.", "Iron rain at noon. Bring the metal umbrella."],
	"voltara": ["Please stop holding up metal sticks.", "Ball lightning likes to follow things that run. Walk. Slowly.", "Your hair would stand up now if you were not wearing a helmet."],
	"solara": ["Two suns' worth of sunshine, one pilot's worth of sunscreen.", "The shade is a place too. Visit it.", "When the horizon turns brown, it is not evening."],
}


func setup(s: ExploreScreen) -> void:
	es = s
	Smoke.set_cabin(false)
	cap = s.capsule
	quick = Game.autotest or es.tour
	ck = Cockpit.take()
	ck.position = Vector3(0, 0.34, 0.12)
	ck.rotation.y = PI
	ck.visible = false
	cap.add_child(ck)
	ck.set_process(false)
	ck.pressed.connect(_pressed)
	s_cabin = _loop("cabin")
	s_rocket = _loop("rocket")
	veil = ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color(0, 0, 0, 0)
	es.add_child(veil)
	es.move_child(veil, 1)


func _loop(f: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = es._load_loop("res://audio/ambient/%s.wav" % f)
	a.volume_db = -60.0
	add_child(a)
	return a


func say(tx: String, hot := false, long := 7.0) -> void:
	msg = tx
	msg_t = long
	msg_hot = hot


# ================================================================== in and out
func set_inside(on: bool) -> void:
	inside = on
	_peek(false)
	ck.visible = on
	ck.set_process(on)
	cap.set_inside(on)
	es.fx_near(on)
	Smoke.set_cabin(on)
	if on:
		es.explorer.visible = false
		es._set_mode("capsule")
		_cargo()


func _cargo() -> void:
	var cols: Array = []
	for c: Dictionary in Game.cargo:
		cols.append(Color.from_hsv(float(absi(hash(str(c["species"]))) % 360) / 360.0, 0.55, 1.0))
	ck.set_cargo(cols)


# (Dec 24) The capsule is built at three quarters of its size, the cabin at full size: it does not fit
# into its own hull. So while you look in from outside, the real cabin stands behind the open door in a
# smaller size. When your eyes pass the door, it grows to full size - exactly around your eyes, so
# the picture stays the same.
const SMALL := 0.62
var peek := false                # the cabin is seen from outside, through the open door
var jamb: MeshInstance3D         # the depth of the door: from the hull to the cabin wall


func _full() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3.ONE * Cockpit.S), Vector3(0, 0.34, 0.12))


func _small() -> Transform3D:
	var b := Basis(Vector3.UP, PI) * Basis.from_scale(Vector3.ONE * Cockpit.S * SMALL)
	# the two doors lie behind each other
	var at := cap.model.transform * Vector3(-0.83, Capsule.DOOR_C.y + 0.02, Capsule.DOOR_C.x + 0.05)
	return Transform3D(b, at - b * Cockpit.pt(Cockpit.DOOR[0], Cockpit.DOOR[1]))


func _peek(on: bool) -> void:
	if on and jamb == null:
		_make_jamb()
	peek = on
	cap.set_open(on)
	ck.transform = _small() if on else _full()
	ck.visible = on
	ck.set_process(on)
	ck.suit.visible = not on
	ck.door.visible = not on
	for g: Node3D in ck.panes:
		g.visible = not on
	if jamb != null:
		jamb.visible = on
	if on:
		_cargo()
		_glass(0.0)
		ck.power_want = 1.0


func _make_jamb() -> void:
	var to_ck := _small().affine_inverse() * cap.model.transform
	var mid := Cockpit.pt(Cockpit.DOOR[0], Cockpit.DOOR[1])
	var hull_mid := to_ck * Capsule.door_pt(-1.0, Vector2.RIGHT, 0.0, 0.0)
	var o := Cockpit._outline(Cockpit.DOOR, 0.004, 96)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var id := PackedInt32Array()
	var bk := to_ck.basis.orthonormalized()
	for i in o.size() + 1:
		var a: Vector3 = o[i % o.size()]
		# (which way from the middle, seen on the side of the hull)
		var d := bk.inverse() * (a - mid)
		var b := to_ck * Capsule.door_pt(-1.0, Vector2(d.z, d.y), 0.99, 0.004)
		var n := ((mid + hull_mid) * 0.5 - (a + b) * 0.5)
		var ax := (b - a).normalized()
		n = (n - ax * n.dot(ax)).normalized()
		vs.append_array(PackedVector3Array([a, a.lerp(b, 0.5), b]))
		ns.append_array(PackedVector3Array([n, n, n]))
	for i in o.size():
		for j in 2:
			var c := i * 3 + j
			id.append_array(PackedInt32Array([c, c + 3, c + 1, c + 1, c + 3, c + 4]))
	var k := Suit.Kit.new()
	k.add(Suit._plain(vs, ns, id), Color("#8f8c82"), Suit.SHELL)
	jamb = MeshInstance3D.new()
	jamb.mesh = k.mesh()
	jamb.material_override = ck.mat
	jamb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jamb.layers = Cockpit.CABIN
	ck.add_child(jamb)


## Walk up, open the door, climb in
func board() -> void:
	if seq != "" or es.mode != "foot" or es.cine_on:
		return
	if es.riding:
		es._dismount()
	if quick:
		_sit_down()
		return
	seq = "in"
	st = 0.0
	step = 0
	es.close_window()
	es._set_mode("getting_in")
	es.explorer.visible = true
	es.explorer.controls = false
	es.explorer.vel = Vector3.ZERO
	from_p = es.explorer.position
	cam_a = es.cam.global_transform


func _sit_down() -> void:
	es.explorer.process_mode = Node.PROCESS_MODE_INHERIT
	set_inside(true)
	phase = "ground"
	ck.power = 1.0
	ck.power_want = 1.0
	ck.look = Vector2(-0.16, -0.20)
	looked = false
	st = 0.0
	ck.door_k = 0.0
	ck._process(0.0)
	cap.door_want = 0.0
	cap.door_k = 0.0


func get_out(then := Callable()) -> void:
	if seq != "" or not inside or not cap.landed or es.leaving:
		return
	after_out = then
	out_spot = _free_spot()
	if quick:
		_stand_outside()
		return
	seq = "out"
	st = 0.0
	step = 0
	es._set_mode("getting_out")
	es.explorer.visible = false
	ck.press(ck.index_of("door"))


## Next to the door (right side), or wherever there is room
func _free_spot() -> Vector3:
	var w := es.world
	for side: Vector3 in [cap.right(), -cap.right(), -cap.heading, cap.heading]:
		var p := cap.position + side * 2.1
		if not w.walk_blocked(p) and w.terrain.slope(p) < 0.5:
			return p
	return cap.position + cap.right() * 2.5


func _stand_outside() -> void:
	var u := cap.up()
	var away := out_spot - cap.position
	away = (away - u * away.dot(u)).normalized()
	es.explorer.process_mode = Node.PROCESS_MODE_INHERIT
	es.explorer.set_down(out_spot - u * 0.7, away)
	es.explorer.pitch = 0.0
	ck.door_k = 0.0
	set_inside(false)
	if not quick:
		# (it swings shut behind you; the cabin is lit until then)
		_peek(true)
		cap.door_k = 1.0
		cap.door_want = 0.0
	es._set_mode("foot")
	seq = ""
	if es.crate_in_capsule:
		es.crate_in_capsule = false
		es._spawn_crate(false)
		es.show_toast("You set the mine crate down next to the capsule.", UI.CYAN)
	if after_out.is_valid():
		var f := after_out
		after_out = Callable()
		f.call()


func _face(target: Vector3, k: float) -> void:
	var ex := es.explorer
	var u := ex.position.normalized()
	var hd := target - ex.position
	hd = (hd - u * hd.dot(u)).normalized()
	ex.heading = ex.heading.slerp(hd, k).normalized() if ex.heading.dot(hd) > -0.99 else hd
	ex.heading = (ex.heading - u * ex.heading.dot(u)).normalized()
	ex.basis = Basis(u.cross(ex.heading).normalized(), u, ex.heading)


const T_LEVER := 0.30            # (after you have arrived at the door) your hand is on the lever
const T_LEAN := 1.05             # the door is open: you bend down
const T_PASS := 1.90             # your eyes pass the door
const T_SEAT := 3.20             # you sit
var walk_t := 0.4
var eye_a := Transform3D.IDENTITY  # where your eyes were: at the door (world), then in the door (cabin)


## Walk round the capsule to its door (never through it): 0 .. 1
func _walk_to_door(k: float, delta: float, stand: Vector3) -> void:
	var ex := es.explorer
	var u := cap.up()
	var a := from_p - cap.position
	var b := stand - cap.position
	a -= u * a.dot(u)
	b -= u * b.dot(u)
	var ang := a.signed_angle_to(b, u)
	var r := lerpf(a.length(), b.length(), k)
	r = maxf(r, lerpf(1.95, b.length(), smoothstep(0.7, 1.0, k)) * smoothstep(0.0, 0.25, k) if absf(ang) > 0.9 else 0.0)
	var was := ex.position
	ex.position = es.world.ground_point(cap.position + a.normalized().rotated(u, ang * k) * r)
	if delta > 0.0:
		ex.vel = (ex.position - was) / delta


func _seq_in(delta: float) -> void:
	var ex := es.explorer
	var u := cap.up()
	var r := cap.right()
	var hole := cap.model.global_transform * Capsule.door_pt(-1.0, Vector2.RIGHT, 0.0, 0.0)
	var mid := cap.position + cap.heading * (Capsule.DOOR_C.x * Capsule.SIZE)
	var stand := es.world.ground_point(mid + r * 1.50 - cap.heading * 0.16)
	if st <= delta * 1.5:
		from_p = ex.position
		var fa := from_p - cap.position
		var fb := stand - cap.position
		var way := absf((fa - u * fa.dot(u)).signed_angle_to(fb - u * fb.dot(u), u)) * 1.75 + absf(fa.length() - fb.length())
		walk_t = clampf(way / 3.2, 0.25, 1.5)
		ex.set_first_person(true)
	var ti := st - walk_t
	if ti < T_PASS:
		_walk_to_door(smoothstep(0.0, 1.0, clampf(st / walk_t, 0.0, 1.0)), delta, stand)
		if ti > 0.0:
			ex.vel = Vector3.ZERO
		_face(hole, minf(1.0, delta * 7.0))
		var want_p := -atan2((ex.eye() - hole).dot(u) - 0.10, maxf(0.4, (ex.eye() - hole).slide(u).length()))
		ex.pitch = lerpf(ex.pitch, want_p, minf(1.0, delta * 6.0))
		if ti > T_LEVER - 0.28 and step == 0:
			step = 1
			ex.suit.play("reach", 0.7)
		if ti > T_LEVER and step == 1:
			step = 2
			es.world.play_sfx("clank", 0.7)
			es.world.play_sfx("door", 0.9)
			ck.power = 0.0
			_peek(true)
			cap.door_want = 1.0
		var want := es._eye_transform()
		var e := smoothstep(0.0, minf(0.35, walk_t), st)
		var tr := Transform3D(cam_a.basis.orthonormalized().slerp(want.basis.orthonormalized(), e), cam_a.origin.lerp(want.origin, e))
		es.cam.fov = lerpf(es.cam.fov, ExploreScreen.FP_FOV, minf(1.0, delta * 5.0))
		if ti < T_LEAN:
			eye_a = tr
			es.cam.global_transform = tr
			ex.suit.trunk_off = true         # (only the arms: your own chest would stand in the picture)
			ex.suit.fp_update(tr, ex, delta)
			return
		# you bend down in front of the opening and go through it head first
		var k := (ti - T_LEAN) / (T_PASS - T_LEAN)
		k = k * k * (2.2 - 1.2 * k)
		var before := hole + r * 0.42 + u * 0.10
		var p := eye_a.origin.lerp(before, k).lerp(before.lerp(hole, k), k)
		var to := ck.global_transform * Vector3(-0.30, -0.14, 0.10)
		var bs := Basis.looking_at(to - hole, u) * Basis(Vector3.BACK, 0.10)
		tr = Transform3D(eye_a.basis.slerp(bs.orthonormalized(), smoothstep(0.0, 0.85, k)), p)
		es.cam.global_transform = tr
		ex.suit.trunk_off = true         # (only the arms: your own chest would stand in the picture)
		ex.suit.fp_update(tr, ex, delta)
		_hold_frame(tr, k)
		return
	if step < 3:
		# through the door: from here on you are in the cabin
		step = 3
		var near := ck.global_transform.affine_inverse() * es.cam.global_transform
		set_inside(true)
		es._set_mode("getting_in")
		ex.visible = false
		ck.suit.visible = false
		ck.door.visible = false
		jamb.visible = true
		ck.door_k = 1.0
		cap.door_k = 0.0
		cap.door_want = 0.0
		ck.look = Vector2(0.0, -0.10)
		eye_a = Transform3D(near.basis.orthonormalized(), near.origin)
		es.world.play_sfx("clank", 0.35)
	# over the edge, turning to the front, down into the seat
	var q := clampf((ti - T_PASS) / (T_SEAT - T_PASS), 0.0, 1.0)
	var f := smoothstep(0.0, 1.0, q)
	f = lerpf(q, f, 0.65)
	var seat := ck.global_transform.affine_inverse() * ck.eye()
	var over := Vector3(0.16, 0.06, 0.10)
	var lp := eye_a.origin.lerp(over, f).lerp(over.lerp(seat.origin, f), f)
	var turn_k := smoothstep(0.08, 0.92, q)
	var lb := eye_a.basis.slerp(seat.basis.orthonormalized(), turn_k) * Basis(Vector3.BACK, -0.10 * sin(q * PI))
	es.cam.fov = ExploreScreen.FP_FOV
	es.cam.global_transform = Transform3D(ck.global_basis.orthonormalized() * lb, ck.global_transform * lp)
	ck.suit.visible = q > 0.62
	if q > 0.35 and jamb.visible:
		jamb.visible = false
		ck.door.visible = true
	if q >= 1.0:
		seq = ""
		es.world.play_sfx("thud", 0.35)
		_sit_down()
		# (the door swings shut now, `update` does that)
		ck.look = Vector2(0.0, -0.10)
		ck.door_k = 1.0
		ck._process(0.0)


## Your hands on the frame of the door while you climb through
func _hold_frame(tr: Transform3D, k: float) -> void:
	var fp := es.explorer.suit.fp.global_transform.affine_inverse()
	var x := smoothstep(0.02, 0.35, k) * (1.0 - smoothstep(0.80, 1.0, k))
	if x <= 0.0:
		return
	for right: bool in [true, false]:
		var sx := 1.0 if right else -1.0
		# (facing the capsule, its front is on your right: one hand high in front, one low behind)
		var side := signf(tr.basis.x.dot(cap.heading)) * sx
		var g := cap.model.global_transform * Capsule.door_pt(-1.0, Vector2(side * 0.95, 0.35 if right else -0.15), 1.0, 0.03)
		var goal := fp * g
		var sh := Vector3(sx * 0.24, -0.26, 0.05)
		var to := goal - sh
		goal = sh + to.limit_length(0.66)
		var hand0 := Vector3(sx * 0.30, -0.80, -0.10)
		var elbow0 := Vector3(sx * 0.32, -0.52, 0.02)
		var hand := hand0.lerp(goal - to.normalized() * 0.09, x)
		var elbow := elbow0.lerp(sh.lerp(goal, 0.45) + Vector3(sx * 0.10, -0.12, 0.0), x)
		es.explorer.suit.place_arm(right, elbow, hand, 0.8, Suit.FP_SCALE)


func _seq_out(delta: float) -> void:
	var u := cap.up()
	if st < 1.05:
		ck.look = ck.look.lerp(Vector2(-1.62, -0.08), minf(1.0, delta * 6.0))
		ck.lever.rotate_object_local(Vector3.BACK, -delta * 2.4 if st > 0.24 and st < 0.62 else 0.0)
		if st > 0.36 and step == 0:
			step = 1
			es.world.play_sfx("clank", 0.7)
			es.world.play_sfx("door", 0.9)
		if st > 0.45:
			ck.door_k = minf(1.0, ck.door_k + delta / 0.55)
		es.cam.fov = lerpf(es.cam.fov, ExploreScreen.FP_FOV, minf(1.0, delta * 5.0))
		es.cam.global_transform = ck.eye()
		cam_a = es.cam.global_transform
		return
	# out through the door, a small jump down
	if step < 2:
		step = 2
		var away := out_spot - cap.position
		away = (away - u * away.dot(u)).normalized()
		es.explorer.set_down(out_spot - u * 0.7, away)
		es.explorer.pitch = -0.05
		es.explorer.controls = false
	var k := clampf((st - 1.05) / 0.75, 0.0, 1.0)
	if k > 0.42 and inside:
		inside = false
		cap.set_inside(false)
		cap.door_k = 1.0
		_peek(true)
		es.fx_near(false)
	var b := es._eye_transform()
	var e := smoothstep(0.0, 1.0, k)
	var o := cam_a.origin.lerp(b.origin, e) + u * sin(e * PI) * 0.10
	es.cam.global_transform = Transform3D(cam_a.basis.orthonormalized().slerp(b.basis.orthonormalized(), e), o)
	if k >= 1.0:
		es.world.play_sfx("thud", 0.4)
		es.explorer.suit.land = 0.6
		_stand_outside()


# ================================================================== every frame
func update(delta: float) -> void:
	st += delta
	pt += delta
	msg_t -= delta
	if msg_t < 0.0:
		msg = ""
	match seq:
		"in": _seq_in(delta)
		"out": _seq_out(delta)
	_fly(delta)
	var vol := inside or seq == "out"
	_sound(s_cabin, 0.35 if vol else 0.0, delta)
	_sound(s_rocket, thrust() * (1.0 if vol else 0.8), delta)
	s_rocket.pitch_scale = 0.8 + thrust() * 0.35
	if peek and seq == "" and cap.door_k <= 0.0:
		_peek(false)
		ck.visible = false
		ck.set_process(false)
		es.world.play_sfx("clank", 0.5)
	# down again: the seat comes up, so that you see the land in front of you
	if phase == "ground" and ck.sit < 1.0:
		sit_wait -= delta
		if sit_wait <= 0.0:
			ck.sit = move_toward(ck.sit, 1.0, delta / 1.3)
	if not inside:
		return
	# the cabin leans with the flight
	ck.basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, tilt) * Basis(Vector3.BACK, roll) * Basis.from_scale(Vector3.ONE * Cockpit.S)
	if ck.door_k > 0.0 and seq == "" and phase == "ground":
		if ck.door_k >= 1.0:
			es.world.play_sfx("door_shut", 0.9)
		ck.door_k = maxf(0.0, ck.door_k - delta / 0.6)
		if ck.door_k == 0.0:
			es.world.play_sfx("clank", 0.8)
			es.shake = maxf(es.shake, 0.06)
	if seq == "" and not looked and ((phase == "ground" and ck.door_k < 0.35 and st < 4.0) or phase in ["count", "ascent"]):
		ck.look = ck.look.lerp(Vector2(0.0, -0.10 if phase == "ground" else 0.02), minf(1.0, delta * 2.6))
	_glass(delta)
	_alarm(delta)
	hud_t -= delta
	if hud_t <= 0.0:
		hud_t = 0.1
		_hud()


var sit_wait := 0.0
var looked := false
func turn(rel: Vector2) -> void:
	looked = true
	ck.turn(rel)


func camera(delta: float) -> void:
	es.cam.fov = lerpf(es.cam.fov, ExploreScreen.FP_FOV, minf(1.0, delta * 6.0))
	es.cam.global_transform = ck.eye()


func thrust() -> float:
	return ck.thr if phase in ["descent", "count", "ascent"] else 0.0


func _sound(a: AudioStreamPlayer, k: float, delta: float) -> void:
	if a.stream == null:
		return
	if k > 0.02 and not a.playing:
		a.play()
	a.volume_db = lerpf(a.volume_db, linear_to_db(maxf(k * 0.8, 0.0008)), minf(1.0, delta * 5.0))
	if a.volume_db < -58.0 and a.playing and k <= 0.02:
		a.stop()


## The weather on the window
func _glass(delta: float) -> void:
	var w := es.world
	var wt := w.weather
	var storm := es.storm_k()
	var cold := w.pid == "glacia"
	frost = move_toward(frost, (0.22 + 0.6 * storm) if cold else 0.0, delta * 0.12)
	var dc: Color = {"ferrum": Color("#3a2c26"), "pebble": Color("#8a8076"), "solara": Color("#d8b070"), "mycelia": Color("#9a5ac8"), "verdis": Color("#8a7a4a")}.get(w.pid, Color("#8a7a66"))
	dust = move_toward(dust, 0.10 + 0.75 * storm if not w.pid in ["glacia", "aquora", "voltara"] else 0.05, delta * 0.10)
	if ck.wipe_t > 0.4:
		dust = move_toward(dust, 0.05, delta * 0.2)
	ck.outside(w.sun_dir, w.sun.light_color, clampf(w.daylight, 0.03, 1.0) * clampf(1.0 - float(wt.dark) * 0.9, 0.1, 1.0), clampf(float(wt.rain) * 1.1, 0.0, 1.0) if phase in ["ground", "count"] else 0.0,
		frost, Color(dc, dust if phase in ["ground", "count"] else 0.05), heat)


func _alarm(delta: float) -> void:
	var on := es.hz_state != "calm" or cap.hull() < 99.0 and phase == "ground"
	var e := 0.0
	if on:
		e = (0.9 if es.hz_state != "calm" else 0.35) * (0.5 + 0.5 * sin(es.t * (6.0 if es.hz_state != "calm" else 2.4)))
	ck.alarm.light_energy = lerpf(ck.alarm.light_energy, e, minf(1.0, delta * 8.0))
	buzz_t -= delta
	if es.hz_state == "warn" and buzz_t <= 0.0:
		buzz_t = 1.6
		es.world.play_sfx("beep", 0.35)


# ================================================================== flying
## Coming down from the ship
func start_descent() -> void:
	phase = "descent"
	pt = 0.0
	heat = 0.85
	set_inside(true)
	ck.power = 1.0
	ck.thr = 0.0
	ck.look = Vector2(0, -0.05)
	last_alt = cap.altitude()
	tilt = -(_dip(last_alt) + 0.10)
	es.capsule.landed = false


## The landing was a film (LoadingScreen.play_film): you sit in the capsule on the ground
func start_landed() -> void:
	phase = "ground"
	pt = 0.0
	st = 10.0
	set_inside(true)
	ck.power = 1.0
	ck.power_want = 1.0
	ck.thr = 0.0
	ck.look = Vector2(0, -0.10)
	tilt = 0.0
	roll = 0.0
	heat = 0.0
	es.arriving = 0.0


func touched_down() -> void:
	var nm := str(es.pl["name"])
	say("Touchdown. Welcome to %s, pilot!" % nm, false, 9.0)
	es.show_toast("%s. Open the door and step out: 1" % nm, UI.CYAN)


func _fly(delta: float) -> void:
	match phase:
		"descent": _down(delta)
		"count": _count(delta)
		"ascent", "drift": _up(delta)


func _down(delta: float) -> void:
	if film:
		return
	if es.loader != null and is_instance_valid(es.loader) and not es.loader.done:
		return
	var d := minf(delta, 1.0 / 25.0)
	var u := cap.up()
	var alt := cap.altitude()
	var ground := Capsule.HOVER - 0.2
	var v := (alt - ground) * 0.62 + 1.5
	cap.position -= u * minf(alt - ground, d * v)
	spd = v
	heat = move_toward(heat, 0.0, d * 0.42)
	# nose down at first, so that you see where you land - then she levels out
	tilt = -(_dip(alt) + 0.10) * smoothstep(2.0, 16.0, alt)
	roll = sin(pt * 0.9) * 0.05 * smoothstep(2.0, 30.0, alt)
	ck.thr = lerpf(ck.thr, clampf(1.0 - alt / 60.0, 0.15, 0.9), minf(1.0, d * 2.0))
	ck.shake = heat * 1.6 + ck.thr * 0.45
	ck.g_vec = Vector3.DOWN * (1.0 + 0.4 * ck.thr) + Vector3(roll * 2.0, 0, 0)
	if alt < 12.0 and step != 7:
		step = 7
		es.world.make_noise(cap.position, 1.5)
		es._cloud_dust(cap.position, 1.0)
	if cap.altitude() <= Capsule.HOVER + 0.08:
		phase = "ground"
		pt = 0.0
		st = 10.0
		ck.thr = 0.0
		cap.position = u * (es.world.floor_radius(cap.position) + ground)
		cap.landed = true
		tilt = 0.0
		roll = 0.0
		heat = 0.0
		es.arriving = 0.0
		es.shake = 0.45
		ck.shake = 0.0
		ck.pip_v += Vector3(0.1, 0.55, -0.35)
		es.world.play_sfx("touchdown", 1.1)
		es._cloud_dust(cap.position, 1.6)
		var nm := str(es.pl["name"])
		say("Touchdown. Welcome to %s, pilot!" % nm, false, 9.0)
		es.show_toast("%s. Open the door and step out: 1" % nm, UI.CYAN)
		if quick:
			get_out()


## How far below the level the horizon of this small round world lies at a height
func _dip(alt: float) -> float:
	return acos(clampf(es.world.radius / (es.world.radius + maxf(alt, 0.0)), 0.0, 1.0))


func launch() -> void:
	if phase != "ground" or seq != "" or not inside:
		return
	if es.hz_state != "calm":
		_no("Not in this %s! Wait until it is over." % str(es.hz()[1]).to_lower())
		return
	if Game.capsule_needs_fix() or cap.crashed():
		_no("The hull is damaged. Repair it from outside first.")
		es.show_toast("Your capsule can't fly like this. Get out and repair it: R", UI.ORANGE)
		return
	phase = "count"
	pt = 0.0
	step = 0
	ck.cover_want = 1.0
	looked = false
	es._save_state()
	say("Doors locked. Hold on to your animals!", false, 6.0)


func _no(tx: String) -> void:
	say(tx, true, 6.0)
	es.world.play_sfx("beep", 0.9)
	es.show_toast(tx, UI.ORANGE)


func _count(delta: float) -> void:
	var n := 3.0 - pt
	if up_film == null and pt > 0.35 and pt < 1.2 and Films.has_away(es.pid) and not es.tour:
		up_film = LoadingScreen.departure(es)
	if int(ceilf(n)) != int(ceilf(n + delta)):
		es.world.play_sfx("beep", 0.7)
	var k := smoothstep(1.4, 3.2, pt)
	ck.thr = lerpf(ck.thr, k, minf(1.0, delta * 3.0))
	ck.shake = k * 1.5
	es.shake = maxf(es.shake, k * 0.05)
	if pt > 0.1 and not Films.has_away(es.pid):
		_whole_planet()
	if pt > 1.8 and step == 0:
		step = 1
		es._cloud_dust(cap.position, 1.4)
	if pt >= 3.0:
		phase = "ascent"
		pt = 0.0
		step = 0
		es.leaving = true
		Snd.music("orbit", 6.0)
		cap.no_roof = true
		es.leave_t = 0.0
		cap.landed = false
		es.world.play_sfx("beep_go", 0.8)
		es._cloud_dust(cap.position, 2.0)
		es._hz_off()


func _up(delta: float) -> void:
	var d := minf(delta, 1.0 / 30.0)
	es.leave_t += d
	var t := es.leave_t
	var burn := t < CLIMB_T
	# faster and faster, then the engine stops and you glide
	var v := 2.5 * t + 5.5 * t * t
	if not burn:
		var v1 := 2.5 * CLIMB_T + 5.5 * CLIMB_T * CLIMB_T
		v = v1 * exp(-(t - CLIMB_T) * 0.5)
	spd = v
	cap.position += cap.up() * d * v
	# first the nose goes up - then she rolls over and shows you the whole planet
	tilt = lerpf(0.26 * smoothstep(0.0, 1.4, t), -(_dip(cap.altitude()) + 0.16), smoothstep(1.6, 4.6, t))
	roll = sin(t * 0.8) * 0.06 + 0.16 * smoothstep(3.0, 6.5, t)
	if burn:
		ck.thr = lerpf(ck.thr, 1.0, minf(1.0, d * 3.0))
		ck.shake = 1.9 - 1.1 * smoothstep(1.5, 5.0, t)
		ck.g_vec = Vector3(0, -1.0, 0.55) * (1.0 + 0.9 * smoothstep(0.0, 2.0, t))
	else:
		if phase == "ascent":
			phase = "drift"
			es.world.play_sfx("clank", 0.5)
			say("Engine off. You are floating - look at Pip!", false, 9.0)
			ck.pip_v += Vector3(0.12, 0.32, -0.15)
		ck.thr = move_toward(ck.thr, 0.0, d * 2.0)
		ck.shake = lerpf(ck.shake, 0.0, minf(1.0, d * 5.0))
		ck.g_vec = ck.g_vec.lerp(Vector3.ZERO, minf(1.0, d * 6.0))
	if up_film != null:
		# (Dec 25) the clouds close in round the windows; above them the film of the way up goes on
		var a := cap.altitude()
		white = maxf(white, smoothstep(22.0, 50.0, a))
		ck.sit = minf(ck.sit, 1.0 - clampf((a - 12.0) / 36.0, 0.0, 1.0))      # (the engine presses you into the seat)
		ck.in_cloud(Films.CLOUD.get(es.pid, Color.WHITE), white)
		if white >= 0.999 and step == 0:
			step = 5
			await up_film.play_away(es)
			if is_inside_tree() and step == 5:
				_arrive()
		return
	_whole_planet()
	if t > CLIMB_T + 2.6 and step == 0:
		_arrive()


var up_film: LoadingScreen = null
var white := 0.0                 # how much cloud is round the capsule (0 .. 1: nothing else to be seen)
var pane: GlobePane

## From high up the little world turns into the planet you know from the map: seas, weather, night side
func _whole_planet() -> void:
	var w := es.world
	if w.pid == "pebble":
		return               # (the asteroid looks like itself from anywhere)
	var fade := smoothstep(38.0, 105.0, cap.altitude())
	if pane == null:
		if fade <= 0.0 and phase != "count":
			return
		pane = GlobePane.new()
		w.add_child(pane)
		pane.setup(es.pid, 2048 if film else 1280)
	if phase == "count":
		if not pane.painted:
			pane.warm(es.cam.global_position - es.cam.global_basis.z * 2.0, cap.right(), w.sun_dir)
		elif pt > 0.6:
			pane.visible = false
		return
	pane.put(es.cam.global_position, w.radius + (42.0 * SphereTerrain.FEATURE_SCALE * 1.2 if w.clouds_mat != null else 8.0), cap.right(), fade, w.sun_dir)


func skip() -> void:
	if up_film != null and step == 5:
		up_film.skipped = true
		return
	if es.leaving and step == 0 and es.leave_t > 0.8:
		_arrive()


func _arrive() -> void:
	step = 9
	var n := dest
	var unloaded := Game.unload_cargo() if n < 0 else 0
	es.fade.color = Color(0, 0, 0, 0)
	es.fade_text.text = ("Docking with the ship" if n < 0 else "Course set for %s" % Game.planet(n)["name"]) + ("\n%d animal%s for the Fusion lab" % [unloaded, "" if unloaded == 1 else "s"] if unloaded > 0 else "")
	es.fade_text.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(es.fade, "color:a", 1.0, 0.7)
	tw.parallel().tween_property(es.fade_text, "modulate:a", 1.0, 0.5)
	tw.tween_interval(0.25)
	if n < 0:
		tw.tween_callback(func() -> void: es.main.call("return_to_ship"))
	else:
		tw.tween_callback(func() -> void: es.main.call("travel_to_planet", es.planet_n, n))


# ================================================================== the switches
## What the thing you look at would do ("" = nothing there)
func prompt() -> String:
	if not inside or seq != "" or phase != "ground":
		return ""
	if ck.hot >= 0:
		var id := str(ck.controls[ck.hot][0])
		match id:
			"door": return "[1]  Open the door and step out"
			"launch": return "[1]  Launch: fly %s" % ("up to the ship" if dest < 0 else "to %s" % Game.planet(dest)["name"])
			"dest": return "[1]  Turn the dial: where to fly"
			"lab": return "[1]  Fusion lab: 3 animals become a fighting creature"
			"radio": return "[1]  Call the ship"
			"horn": return "[1]  Pull the horn"
			"pip": return "[1]  Poke Pip"
			_: return "[1]  " + str(ck.controls[ck.hot][4])
	return "[1]  Open the door and step out"


func press() -> void:
	if not inside or seq != "" or phase != "ground" or es.window != null:
		return
	looked = true
	if ck.hot >= 0:
		if str(ck.controls[ck.hot][0]) == "door":
			get_out()
		else:
			ck.press(ck.hot)
	else:
		get_out()


func _destinations() -> Array:
	var o := [-1]
	for n in Game.SUN:
		if n != es.planet_n and Game.can_develop(n):
			o.append(n)
	return o


func _pressed(id: String) -> void:
	var w := es.world
	match id:
		"door":
			pass
		"launch":
			w.play_sfx("click", 0.8)
			if ck.cover_k < 0.5:
				ck.cover_want = 1.0
			launch()
		"dest":
			w.play_sfx("click", 0.7)
			var o := _destinations()
			var i := (o.find(dest) + 1) % o.size()
			dest = int(o[i])
			ck.dial_want = -TAU * i / 9.0
			if dest >= 0 and Game.can_explore(dest):
				ArtList.fetch(str(Game.planet(dest)["id"]))
			if o.size() == 1:
				say("Only the ship so far. Free the next planet first!", false)
			else:
				say("Course: %s." % ("the ship" if dest < 0 else str(Game.planet(dest)["name"])), false, 4.0)
		"lab":
			w.play_sfx("click", 0.8)
			es._open_lab()
		"wiper":
			w.play_sfx("click", 0.7)
			ck.wipe()
		"lights":
			w.play_sfx("click", 0.7)
			ck.light_mode = (ck.light_mode + 1) % 3
		"radio":
			w.play_sfx("click", 0.5)
			w.play_sfx("beep", 0.4)
			talk_i += 1
			var pool: Array = TALK.get(es.pid, ["All quiet up here."])
			var hint := Game.next_step(es.pid)
			var tx: String = str(pool[(talk_i / 2) % pool.size()]) if talk_i % 2 == 0 or hint == "" else hint
			say(tx, false, 10.0)
			es.show_toast("Ship:  " + tx, UI.GREEN)
		"horn":
			ck.pull = 1.0
			w.play_sfx("horn", 1.0)
			w.make_noise(cap.position, 3.0)
			es.shake = maxf(es.shake, 0.08)
			say("Every animal in 100 metres now hates you.", false, 5.0)
		"pip":
			w.play_sfx("squeak", 0.8)
			ck.poke_pip()
		"fan":
			w.play_sfx("click", 0.6)
			ck.fan_v = 0.0 if ck.fan_v > 1.0 else 14.0


# ================================================================== what the screens show
func _hud() -> void:
	ck.hot = ck.aim(es.cam) if phase == "ground" and seq == "" else -1
	var w := es.world
	var h := ck.hud
	var d := h.d
	d["phase"] = "ascent" if phase == "drift" else phase
	d["planet"] = str(es.pl["name"])
	var tt := int(es.t)
	d["clock"] = "%02d:%02d" % [tt / 60, tt % 60]
	d["hull"] = cap.hull()
	d["cargo"] = Game.cargo.size()
	d["cargo_max"] = Game.CARGO_MAX
	d["weather"] = w.weather.current_name()
	d["temp"] = str(es.biome.get("temp", "-"))
	d["gravity"] = float(es.biome.get("gravity", 9.8))
	d["day"] = w.time_name()
	d["door"] = ck.door_k > 0.02
	d["msg"] = msg
	d["msg_hot"] = msg_hot
	d["alt"] = maxf(0.0, cap.altitude() - Capsule.HOVER + 0.2)
	d["speed"] = spd if phase != "ground" else 0.0
	d["pitch"] = tilt
	d["roll"] = roll
	d["thr"] = ck.thr
	d["count"] = 3.0 - pt
	d["sky_c"] = Color(es.pl.get("color", "#2a78b8")).lerp(Color("#6fb8e8"), 0.35)
	d["gnd_c"] = Color(es.pl.get("color", "#5a4630")).darkened(0.35)
	d["hz"] = str(es.hz()[1]) if es.hz_state != "calm" else ""
	d["hz_state"] = es.hz_state
	d["hz_left"] = es.hz_left
	if dest < 0 and phase in ["ground", "count", "ascent", "drift"]:
		h.show_planet("")
		d["dest_name"] = "The ship"
		d["dest_kind"] = "Your home above the planets"
		d["dest_note"] = "Galaxy map, army, laboratory"
		d["dest_nr"] = ""
	else:
		var n := es.planet_n if phase == "descent" else dest
		var p := Game.planet(n)
		h.show_planet(str(p["id"]))
		d["dest_name"] = str(p["name"])
		d["dest_kind"] = str(p.get("kind", ""))
		d["dest_note"] = str(p.get("desc", ""))
		d["dest_nr"] = "%02d" % (n + 1)
	# the scanner: what is around the capsule
	var bl := []
	var rg := 60.0
	var r := cap.right()
	var f := cap.heading
	var near := 0
	for a in w.animals:
		if not is_instance_valid(a):
			continue
		var v: Vector3 = (a as Node3D).global_position - cap.global_position
		var q := Vector2(v.dot(r), -v.dot(f)) / rg
		if q.length() > 0.97:
			continue
		near += 1
		if bl.size() < 40:
			var wl := a as Wildlife
			var tm := wl.temper
			bl.append([q, Color(str(Nature.TEMPER_COLOR.get(tm, "#62e08f"))), "warn" if wl.mad != "" else "a"])
	for s in w.sites:
		if is_instance_valid(s):
			var v2: Vector3 = (s as Node3D).global_position - cap.global_position
			var q2 := Vector2(v2.dot(r), -v2.dot(f)) / rg
			bl.append([q2.limit_length(0.95), Color("#5fd4f4"), "site"])
	d["blips"] = bl
	d["near"] = near
	d["range"] = rg
	d["yaw"] = 0.0
