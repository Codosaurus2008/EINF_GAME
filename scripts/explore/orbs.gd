class_name Orbs
extends Node3D
## (Dec 24) The orb really flies: it goes where you throw it, drops a little on its way and catches
## the first animal it touches. Animals run and birds circle high above you, so aim ahead of
## them - the small dot shows where. A miss bounces off the ground and goes out.
## (Dec 23) Catching animals: you throw a bio-orb. It wraps the animal in light, the animal
## shrinks into it, and the orb floats along behind you like a lantern - as many as the
## capsule's hold takes. A caught animal is yours at once (it already counts for the fusion
## lab); when you come back to the capsule all orbs fly in on their own. Nothing has to be
## carried any more.

const RANGE := 46.0              # how far you can aim
const SPEED := 31.0              # m/s
const DROP := 5.0                # m/s2
const ORB_R := 0.17              # an orb with an animal in it
const BREAK_TIME := 14.0         # an animal that broke free is weaker for so long (s)
const GAP := 0.52                # distance between the orbs of the chain

const GLASS := "shader_type spatial;
render_mode cull_back, depth_draw_never, specular_schlick_ggx, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.4, 0.9, 1.0, 1.0);
uniform float power = 1.0;
uniform sampler3D noise3 : filter_linear, repeat_enable;
varying vec3 lp;
void vertex() { lp = NORMAL; }
void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	float sw = texture(noise3, lp * 0.35 + vec3(0.0, TIME * 0.07, TIME * 0.05)).r;
	float band = smoothstep(0.52, 0.62, sw) * 0.5;
	// a bright window of sky on the glass
	float glint = smoothstep(0.86, 0.93, dot(normalize(NORMAL), normalize(vec3(-0.45, 0.62, 0.64))));
	ALBEDO = tint.rgb * 0.4;
	EMISSION = tint.rgb * (f * 1.5 + band * 0.45) * power + vec3(glint) * 0.8;
	ALPHA = clamp(f * 0.85 + band * 0.25 + glint * 0.7 + 0.07, 0.0, 1.0) * clamp(power, 0.0, 1.0);
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
}
"
static var _sh: Shader

var es: ExploreScreen
var world: SphereWorld
var list: Array = []              # orbs: {node, ball, mat, w, st, k, from, vel, pos, size}
var aim: Wildlife = null          # the animal a throw would catch now
var cool := 0.0
var tint := Color("#e8c48c")


func setup(s: ExploreScreen) -> void:
	es = s
	world = s.world
	name = "Orbs"
	tint = Color(s.pl["accent"]).lerp(Color("#f0d9a8"), 0.45)


## Animals in tow (or on the way into an orb)
func count() -> int:
	return list.size()


func why_not(w: Wildlife) -> String:
	if w.loc == "sessile":
		return "%s is rooted to the ground." % w.title
	if w.loc == "burrow" and w.submerged > 0.5:
		return "It is hiding under the ground."
	if w.tame != "":
		return "The %s is your companion already." % w.title
	return ""


## The animal closest to the middle of the view (within about 11 degrees)
func _find_aim() -> Wildlife:
	lead = Vector3.ZERO
	lock = 0.0
	if es.mode != "foot" or es.window != null or es.quests != null or es.crate_held or es.held != null:
		return null
	var e := es.cam.global_position
	var ld := -es.cam.global_basis.z
	var best: Wildlife = null
	var best_s := 1e9
	for a in world.animals:
		if not is_instance_valid(a) or a == es.riding:
			continue
		var w := a as Wildlife
		if w == null or w.held or not w.visible or why_not(w) != "":
			continue
		var to := mid_of(w) - e
		var d := to.length()
		if d > RANGE or d < 0.3 or d > es.cap_aim:          # (nothing behind the capsule you look at)
			continue
		var ang := acos(clampf(to.dot(ld) / d, -1.0, 1.0))
		var ok := 0.12 + atan2(w.size * 0.8, d) * 1.2
		if ang > ok:
			continue
		var s := ang / ok + d * 0.02
		if s < best_s:
			best_s = s
			best = w
	if best != null:
		lead = _lead(best)
		var off := acos(clampf((lead - e).normalized().dot(ld), -1.0, 1.0))
		lock = 1.0 - smoothstep(0.02, 0.055, maxf(0.0, off - atan2(best.size * 0.5, lead.distance_to(e))))
	return best


static func mid_of(w: Wildlife) -> Vector3:
	return w.position + w.position.normalized() * (w.size * 0.45 + w.spring)


## Where to aim: ahead of a moving animal, a little above a far one
var lead := Vector3.ZERO
var lock := 0.0                   # 1 = a throw now will hit


func _lead(w: Wildlife) -> Vector3:
	var from := es.cam.global_position
	var p := mid_of(w)
	var tt := 0.0
	for i in 3:
		tt = p.distance_to(from) / SPEED + 0.27
		p = mid_of(w) + w.vel_now * tt
	var fl := tt - 0.27
	return p + p.normalized() * 0.5 * DROP * fl * fl


## Throw an orb where you look (a little help when you aim nearly right)
func throw_orb() -> bool:
	if cool > 0.0:
		return true
	if Game.cargo.size() + _flying() >= Game.CARGO_MAX:
		es.show_toast("All %d orbs are full - fuse some animals first: 0 at the capsule." % Game.CARGO_MAX, UI.ORANGE)
		return true
	cool = 0.5
	es.explorer.suit.play("throw", 0.62)
	es.world.play_sfx("orb_throw", 0.5)
	var o := _make(null)
	o["st"] = "wait"
	throws += 1
	return true


var throws := 0


func _launch(o: Dictionary) -> void:
	var e := es.cam.global_position
	var ld := -es.cam.global_basis.z
	var goal := e + ld * 30.0
	aim = _find_aim()
	if aim != null:
		var want := (lead - e).normalized()
		var off := acos(clampf(want.dot(ld), -1.0, 1.0))
		ld = ld.slerp(want, 1.0 if lock > 0.5 else (0.55 if off < 0.16 else 0.0)).normalized()
		goal = e + ld * maxf(2.0, lead.distance_to(e))
		# (Dec 26: well aimed, the orb follows an animal that jumps aside at the last moment - a little)
		if lock > 0.5 or off < 0.16:
			o["at"] = aim
	else:
		goal += e.normalized() * 0.5 * DROP * 0.8
	o["v"] = (goal - (o["pos"] as Vector3)).normalized() * SPEED
	if es.riding:
		o["v"] = (o["v"] as Vector3) + es.ride_vel * 0.6


## One step of a flying orb: true when it is gone or has caught something
func _fly(o: Dictionary, delta: float) -> void:
	var p: Vector3 = o["pos"]
	var v: Vector3 = o["v"]
	var u := p.normalized()
	v -= u * DROP * delta
	if int(o["hops"]) == 0 and is_instance_valid(o.get("at")) and not (o["at"] as Wildlife).held:
		var to := mid_of(o["at"]) - p
		var fl2 := to.length() / SPEED
		to = (to + u * 0.5 * DROP * fl2 * fl2).normalized()
		if to.dot(v.normalized()) > 0.3:
			v = v.normalized().slerp(to, minf(1.0, delta * 6.0)) * v.length()
	var q := p + v * delta
	if int(o["hops"]) < 2:
		for a in world.animals:
			if not is_instance_valid(a) or a == es.riding:
				continue
			var w := a as Wildlife
			if w == null or w.held or not w.visible:
				continue
			var c := mid_of(w)
			var near := Geometry3D.get_closest_point_to_segment(c, p, q)
			if near.distance_to(c) > (0.45 if is_instance_valid(o.get("at")) and w == o["at"] else 0.26) + w.size * 0.55:
				continue
			var why := why_not(w)
			if why == "":
				# (Dec 25) strong animals crack the glass and break free: it takes two or three
				# orbs in a row (within BREAK_TIME) until one holds
				var need := Nature.orbs_needed(w.species_id)
				var had := w.cracks if es.t - w.crack_at < BREAK_TIME else 0
				if had + 1 < need:
					w.cracks = had + 1
					w.crack_at = es.t
					o["pos"] = near
					o["st"] = "out"
					o["k"] = 0.0
					Effects.sparks(world, near, u, 1.3)
					world.play_sfx("orb_crack", 0.7)
					es.on_broke_free(w, w.cracks, need)
					return
				o["pos"] = near
				o["w"] = w
				o["size"] = maxf(w.size, 0.05)
				o["st"] = "wrap"
				o["k"] = 0.0
				w.set_held(true)
				o["trait"] = CatchTraits.on_planet(world, w, w.aquatic())
				Effects.sparks(world, c, u, 1.0)
				world.play_sfx("orb_catch", 0.45)
				es.on_caught(w, near.distance_to(es.explorer.position))
				return
			if int(o["hops"]) == 0:
				es.show_toast(why, UI.ORANGE)
			v = (near - c).normalized() * v.length() * 0.3
			o["hops"] = int(o["hops"]) + 1
			q = near
			break
	# the ground, rocks and floating islands
	var fl := world.walk_radius(q) + 0.09
	var rock := world.top_under(q, q.length(), 0.3)
	fl = maxf(fl, rock + 0.09 if rock > 0.0 else 0.0)
	var solid := world.isles != null and world.isles.solid(q)
	var sure: bool = int(o["hops"]) == 0 and is_instance_valid(o.get("at")) and not (o["at"] as Wildlife).held
	if sure and not solid and q.length() < fl and fl - q.length() < 0.35:
		# (Dec 26: a well-aimed orb skims over a bump in the ground - it used to bounce off half way to a small
		# animal that stood there in plain view)
		q = q.normalized() * fl
		v -= u * minf(v.dot(u), 0.0)
	elif q.length() < fl or solid:
		var n := q.normalized() if not solid else -v.normalized()
		v = (v - n * v.dot(n) * 1.55) * 0.5
		q = q.normalized() * maxf(fl, q.length()) if not solid else p
		o["hops"] = int(o["hops"]) + 1
		world.play_sfx("thud", 0.12)
		if world.is_water(q):
			world.splash(q, 0.12)
			o["k"] = 9.0
	o["pos"] = q
	o["v"] = v


## Knocked out: the orbs burst and the animals in them run free again
func spill() -> int:
	var n := 0
	for o: Dictionary in list.duplicate():
		var w: Wildlife = o["w"] if is_instance_valid(o["w"]) else null
		if w != null and str(o["st"]) in ["tow", "wrap", "home"]:
			if bool(o["mine"]):
				Game.lose_cargo(world.pid, w.species_id)
			w.basis = Basis.IDENTITY
			w.set_held(false)
			w.position = world.ground_point(o["pos"])
			Effects.sparks(world, w.position + w.position.normalized() * 0.4, w.position.normalized(), 0.8)
			n += 1
		_drop(o)
	return n


func _flying() -> int:
	var n := 0
	for o: Dictionary in list:
		if not bool(o["mine"]) and o["w"] != null:
			n += 1
	return n


func _make(w: Wildlife) -> Dictionary:
	if _sh == null:
		_sh = ShaderStore.of(GLASS)
	var n := Node3D.new()
	world.add_child(n)
	n.visible = false
	var ball := MeshInstance3D.new()
	ball.mesh = CMesh.ball(1.0, 24, 14)
	var m := ShaderMaterial.new()
	m.shader = _sh
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("noise3", Looks.noise3())
	ball.material_override = m
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ball)
	# two metal rings around the glass
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = CMesh.ring(0.985, 1.045, 32)
		ring.material_override = WorldProps.std(Color("#cfd6dc"), 0.3, 0.8)
		ring.rotation = Vector3(0.35 if i == 0 else 1.25, 0.0, 0.5 if i == 0 else -0.6)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.add_child(ring)
	var l := OmniLight3D.new()
	l.light_color = tint
	l.light_energy = 0.0
	l.omni_range = 3.2
	l.shadow_enabled = false
	n.add_child(l)
	var o := {"node": n, "ball": ball, "mat": m, "light": l, "w": w, "st": "wait", "k": 0.0, "pos": Vector3.ZERO, "from": Vector3.ZERO, "r": 0.09, "mine": false, "size": maxf(w.size, 0.05) if w != null else 0.2, "spin": randf() * TAU, "v": Vector3.ZERO, "hops": 0}
	list.append(o)
	return o


func _drop(o: Dictionary) -> void:
	(o["node"] as Node3D).queue_free()
	list.erase(o)


## Every frame (called by the planet screen)
func update(delta: float) -> void:
	cool = maxf(0.0, cool - delta)
	aim = _find_aim()
	var ex := es.explorer
	var u := ex.up()
	var chain := 0
	var prev := ex.position + u * 1.15 - ex.heading * 0.55 + ex.right() * 0.32
	var home := es.capsule.position + es.capsule.up() * 0.8
	var at_home := es.mode == "foot" and ex.position.distance_to(es.capsule.position) < 7.5
	for o: Dictionary in list.duplicate():
		var n: Node3D = o["node"]
		var w: Wildlife = o["w"] if o["w"] != null and is_instance_valid(o["w"]) else null
		if w == null and not (str(o["st"]) in ["wait", "fly", "out"]):
			_drop(o)
			continue
		o["k"] = float(o["k"]) + delta
		var k := float(o["k"])
		var big := maxf(float(o["size"]) * 0.75, 0.22)
		var mid: Vector3 = w.position + w.position.normalized() * float(o["size"]) * 0.45 if w != null else o["pos"]
		match str(o["st"]):
			"wait":
				# in the hand while the arm swings
				n.visible = k > 0.05
				o["pos"] = ex.hand_r_point() if not es.first_person else ex.suit.fp_hand_r.global_transform * Vector3(0.02, -0.08, 0.0)
				o["r"] = 0.07
				if k > 0.27:
					o["st"] = "fly"
					o["k"] = 0.0
					_launch(o)
			"fly":
				_fly(o, delta)
				if str(o["st"]) == "fly":
					o["r"] = 0.08
					(o["light"] as OmniLight3D).light_energy = 1.5
					if k > 3.4 or int(o["hops"]) >= 3:
						o["st"] = "out"
						o["k"] = 0.0
			"out":
				# missed: it flickers and goes out
				o["r"] = 0.08 * (1.0 - smoothstep(0.25, 0.5, k))
				(o["light"] as OmniLight3D).light_energy = 1.2 * (0.5 + 0.5 * sin(k * 60.0)) * (1.0 - k * 2.0)
				if k > 0.5:
					Effects.sparks(world, o["pos"], u, 0.3)
					_drop(o)
					continue
			"wrap":
				# the glass grows around the animal, then both shrink together
				var a := smoothstep(0.0, 0.32, k)
				var b := smoothstep(0.42, 0.95, k)
				o["r"] = lerpf(lerpf(0.08, big * 1.25, a), ORB_R, b)
				o["pos"] = mid.lerp(mid + u * 0.5, b) if not o.has("lift") else o["pos"]
				(o["mat"] as ShaderMaterial).set_shader_parameter("power", lerpf(1.0, 2.6, a * (1.0 - b)))
				(o["light"] as OmniLight3D).light_energy = 3.0 * a * (1.0 - b) + 0.5
				_seat(o, w, lerpf(1.0, _small(o), b), b)
				if k >= 1.0:
					o["st"] = "tow"
					o["k"] = 0.0
					_caught(o, w)
			"tow":
				# a chain of lanterns: each orb keeps its distance to the one in front
				var p: Vector3 = o["pos"]
				var pu := p.normalized()
				var want := prev
				var gap := p - prev
				gap -= u * gap.dot(u)
				if chain > 0:
					want = prev + (gap.normalized() if gap.length() > 0.01 else -ex.heading) * GAP
				want += u * (sin(es.t * 1.7 + chain * 1.1) * 0.07)
				var low := world.walk_radius(p) + 0.45
				p = p.lerp(want, 1.0 - exp(-delta * (6.5 if chain == 0 else 9.0)))
				if p.length() < low:
					p = p.normalized() * lerpf(p.length(), low, minf(1.0, delta * 10.0))
				if p.distance_to(prev) > 25.0:
					p = prev
				o["pos"] = p
				o["r"] = ORB_R
				prev = p
				chain += 1
				(o["light"] as OmniLight3D).light_energy = lerpf(0.12, 0.9, 1.0 - world.daylight) if chain <= 3 else 0.0
				o["spin"] = float(o["spin"]) + delta * 0.7
				w.heading = pu.cross(SphereTerrain.surface_basis(pu, float(o["spin"])).x).normalized()
				_seat(o, w, _small(o), 1.0)
				if at_home and k > 0.7 + chain * 0.22:
					o["st"] = "home"
					o["k"] = 0.0
					o["from"] = p
			"home":
				var f2 := smoothstep(0.0, 0.6, k)
				o["pos"] = (o["from"] as Vector3).lerp(home, f2) + u * sin(f2 * PI) * 1.1
				o["r"] = lerpf(ORB_R, 0.05, smoothstep(0.7, 1.0, f2))
				_seat(o, w, _small(o) * lerpf(1.0, 0.3, f2), 1.0)
				if k > 0.6:
					Effects.sparks(world, home, u, 0.7)
					world.play_sfx("orb_home", 0.4)
					world.animals.erase(w)
					w.queue_free()
					_drop(o)
					if list.is_empty():
						_all_home()
					continue
		n.global_position = o["pos"]
		n.basis = SphereTerrain.surface_basis((o["pos"] as Vector3).normalized(), 0.0)
		(o["ball"] as Node3D).scale = Vector3.ONE * float(o["r"])
		(o["ball"] as Node3D).rotation.y = es.t * 0.5 + float(o["spin"])


## How small the animal is inside its orb
func _small(o: Dictionary) -> float:
	return ORB_R * 1.05 / float(o["size"])


func _seat(o: Dictionary, w: Wildlife, s: float, b: float) -> void:
	if b <= 0.0:
		return
	var c: Vector3 = o["pos"]
	var up := c.normalized()
	var place := c - up * float(o["size"]) * s * 0.42
	w.position = (w.position as Vector3).lerp(place, b) if b < 1.0 else place
	var h := w.heading - up * w.heading.dot(up)
	h = h.normalized() if h.length() > 0.01 else SphereTerrain.surface_basis(up, 0.0).z
	w.basis = Basis(up.cross(h).normalized(), up, h).scaled(Vector3.ONE * s)


func _caught(o: Dictionary, w: Wildlife) -> void:
	var tr := str(o.get("trait", ""))
	Game.board_animal(world.pid, w.species_id, tr)
	Game.mark_found(world.pid, "animal:" + w.species_id)
	o["mine"] = true
	var have := Game.sample_count(world.pid) + Game.cargo_of(world.pid)
	var need := Game.SAMPLES_PER_CREATURE
	var nm := w.title + ((" (%s)" % CatchTraits.name_of(tr)) if tr != "" else "")
	if have >= need:
		es.show_toast("%s caught!  You have %d animals - enough for a creature: press 0 at the capsule." % [nm, have], UI.PINK)
	else:
		es.show_toast("%s caught!   %d / %d animals for a creature" % [nm, have, need], UI.GREEN)


func _all_home() -> void:
	var have := Game.sample_count(world.pid) + Game.cargo_of(world.pid)
	if have >= Game.SAMPLES_PER_CREATURE:
		es.show_toast("All orbs are aboard.  Press 0: fuse 3 animals into a fighting creature!", UI.PINK)
	else:
		es.show_toast("All orbs are aboard (%d / %d for a creature)." % [have, Game.SAMPLES_PER_CREATURE], UI.GREEN)
