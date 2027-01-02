class_name ChimeraModel
extends CreatureModel
## A creature made of its parents (Chimera): moves the bones of every parent the way that animal
## moves (Fauna's lists), and on top of it fights.
## (Dec 26) Whole-body attacks: it pounces, rears up and slams down, rams, whips round with its tail,
## bites and shakes; a long-range fighter breathes in and spits, shoots out of a jump, or stamps its
## shot out of the ground. Every blow lands at HIT_T, whatever the movement.

const CLOSE := ["pounce", "slam", "ram", "whip", "shake"]
const FAR := ["spit", "hop", "stamp"]

var skel: Skeleton3D
var parts: Array = []            # [parent's model, its bones -> bones here, the set, true = only the set]
var head_bone := -1
var stride_len := 0.4
var fierce := 0.0
var mv := 0.0
var gt := 0.0
var pace := -1.0                 # how fast it is really walking (its own units per second; < 0: not known)
var rate := 1.0                  # the battle runs this much faster
var rig := {}                    # its limbs: fu fl hu hl (upper / lower, front / hind legs), neck, tail, chest, hips
var feet_z := Vector2(0.3, -0.3) # where its front and its hind feet stand
var soles: Array = []            # [lower leg, the sole of its foot]: the lowest one always touches the ground
var wide := 0.3                  # half its width: so high it lies on its side
var how := ""                    # the attack it is doing
var kick := 0.0                  # (Jan 2) thrown back a little by its own shot, 1 .. 0, while it goes on running
var reach := 0.45                # how far away its victim is (its own units)
var side := 1.0                  # falls and flinches to this side
var _q: Array[Quaternion] = []
var _r: Array[Quaternion] = []
var _last := ""
var flash := 0.0                 # it has just been hit
var _hit := 0.0
var _up := 0.0                   # how high it jumps just now


func play(s: String) -> void:
	super(s)
	match s:
		"attack":
			var l: Array = (CLOSE if bool(weapon.get("melee", true)) else FAR).duplicate()
			if (rig.get("tail", []) as Array).is_empty():
				l.erase("whip")
			if (rig.get("fu", []) as Array).is_empty():
				l.erase("slam")
			l.erase(_last)
			how = l[rng.randi() % l.size()]
			_last = how
		"hurt", "defeat":
			side = -1.0 if rng.randf() < 0.5 else 1.0


func at_rest() -> void:
	super()
	rate = 1.0
	pace = -1.0
	mv = 0.0
	reach = 0.45
	flash = 0.0
	for m: ShaderMaterial in skin_mats:
		m.set_shader_parameter("hit", 0.0)
	for p: CPUParticles3D in fx.values():
		p.speed_scale = 1.0


func _process(delta: float) -> void:
	delta *= rate
	super(delta)
	if skel == null or not is_visible_in_tree():
		return
	mv = move_toward(mv, 1.0 if state in ["walk", "run"] else 0.0, delta * 6.0)
	if pace >= 0.0:
		gt += delta * clampf(pace / maxf(stride_len, 0.02) * TAU, 0.0, 19.0) * maxf(mv, 0.2)
	else:
		gt += delta * TAU * (1.35 if state == "walk" else (2.3 if state == "run" else 0.0)) * maxf(mv, 0.2)
	_bones()


## 0 .. 1 between two moments (soft at both ends)
static func _s(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


## The whole body: it stands, breathes, trots - and throws itself into the fight. All of it turns
## around a point on the ground (its hind feet, its front feet), so that no foot slides or sinks
func _body(delta: float, moving: float) -> void:
	if body == null:
		return
	var st := state_t
	var hc := body_rest.y
	var go := 0.0                    # forwards (its own units)
	var up := 0.0
	var sidew := 0.0
	var pitch := 0.0                 # + = nose down
	var yaw := 0.0
	var roll := 0.0
	var tall := 1.0                  # squashed or stretched
	var about := 0.0                 # the point on the ground (z) it tips over
	var breath := sin(t * turns(1.7))
	tall += breath * 0.010
	if moving > 0.0:
		var g2 := gt * 1.0
		up += absf(sin(g2)) * 0.030 * size * mv
		roll += sin(g2) * 0.022 * mv
		pitch += (0.035 + 0.030 * sin(g2 * 2.0)) * mv
	elif state == "idle":
		# weight from one side to the other
		roll += sin(t * turns(0.8)) * 0.012
		sidew += sin(t * turns(0.8)) * 0.012 * size
	match state:
		"attack":
			var r := reach
			match how:
				"pounce":
					var cr := _s(0.0, 0.16, st) * (1.0 - _s(0.18, 0.26, st))
					var fl := clampf((st - 0.20) / 0.16, 0.0, 1.0)
					var bk := clampf((st - 0.52) / 0.34, 0.0, 1.0)
					go = -0.14 * cr * size + r * _ease_in(fl) * (1.0 - _s(0.0, 1.0, bk))
					up = 0.34 * size * sin(fl * PI) + 0.13 * size * sin(bk * PI)
					pitch = -0.10 * cr - 0.55 * sin(clampf(fl * 1.25, 0.0, 1.0) * PI) + 0.30 * _s(0.75, 1.0, fl) * (1.0 - _s(0.42, 0.60, st))
					tall += -0.17 * cr + 0.10 * sin(fl * PI) - 0.13 * exp(-absf(st - HIT_T - 0.03) * 26.0)
					about = feet_z.y
				"slam":
					var re := _s(0.0, 0.24, st) * (1.0 - _s(0.25, HIT_T, st))
					var hit := _s(0.27, HIT_T, st) * (1.0 - _s(0.55, 0.90, st))
					pitch = -0.86 * re + 0.10 * hit
					go = r * 0.75 * hit - 0.05 * re * size
					tall += 0.07 * re - 0.17 * exp(-absf(st - HIT_T - 0.02) * 22.0)
					roll = 0.10 * side * re
					about = feet_z.y
				"ram":
					var low := _s(0.0, 0.14, st) * (1.0 - _s(0.45, 0.85, st))
					var run := _s(0.17, HIT_T, st) * (1.0 - _s(0.46, 0.90, st))
					go = -0.28 * _s(0.0, 0.15, st) * (1.0 - _s(0.17, 0.30, st)) * size + r * 1.12 * run
					pitch = 0.16 * low - 0.34 * exp(-maxf(st - HIT_T, 0.0) * 9.0) * _s(HIT_T - 0.01, HIT_T + 0.03, st)
					tall += -0.07 * low
					roll = sin(st * 46.0) * 0.05 * run
					up = 0.10 * size * exp(-maxf(st - HIT_T, 0.0) * 9.0) * _s(HIT_T, HIT_T + 0.05, st)
					about = feet_z.x
				"whip":
					var coil := _s(0.0, 0.13, st) * (1.0 - _s(0.14, 0.24, st))
					yaw = side * (-0.55 * coil + TAU * _s(0.13, 0.62, st))
					go = r * 0.72 * _s(0.10, 0.34, st) * (1.0 - _s(0.55, 0.90, st))
					up = 0.12 * size * sin(clampf((st - 0.14) / 0.42, 0.0, 1.0) * PI)
					roll = -side * 0.17 * _s(0.14, 0.26, st) * (1.0 - _s(0.46, 0.66, st))
					tall += -0.11 * coil - 0.08 * exp(-absf(st - 0.60) * 20.0)
				"shake":
					var wi := _s(0.0, 0.20, st) * (1.0 - _s(0.21, 0.31, st))
					var hold := _s(0.25, HIT_T, st) * (1.0 - _s(0.70, 0.93, st))
					go = -0.16 * wi * size + r * 0.95 * hold
					pitch = -0.20 * wi + 0.16 * hold
					yaw = sin((st - HIT_T) * 38.0) * 0.13 * hold * _s(HIT_T, HIT_T + 0.05, st)
					roll = sin((st - HIT_T) * 38.0 + 0.8) * 0.10 * hold * _s(HIT_T, HIT_T + 0.05, st)
					tall += -0.09 * wi
					about = feet_z.y
				"hop":
					var cr2 := _s(0.0, 0.12, st) * (1.0 - _s(0.13, 0.20, st))
					var a := clampf((st - 0.14) / 0.46, 0.0, 1.0)
					up = 0.52 * size * sin(a * PI)
					pitch = -0.34 * sin(a * PI) + 0.18 * exp(-absf(st - HIT_T - 0.05) * 14.0)
					go = -0.20 * size * _s(HIT_T, HIT_T + 0.10, st) * (1.0 - _s(0.62, 0.92, st))
					tall += -0.18 * cr2 + 0.09 * sin(a * PI) - 0.16 * exp(-absf(st - 0.63) * 24.0)
					about = feet_z.y
				"stamp":
					var re2 := _s(0.0, 0.25, st) * (1.0 - _s(0.27, HIT_T, st))
					pitch = -0.58 * re2 + 0.09 * exp(-absf(st - HIT_T - 0.03) * 16.0)
					tall += 0.06 * re2 - 0.15 * exp(-absf(st - HIT_T - 0.02) * 20.0)
					about = feet_z.y
				_:
					# "spit": breathes in, throws its head forward, is pushed back by the shot
					var inn := _s(0.0, 0.27, st) * (1.0 - _s(0.29, HIT_T, st))
					var kick := exp(-maxf(st - HIT_T, 0.0) * 7.0) * _s(HIT_T - 0.02, HIT_T + 0.02, st)
					pitch = -0.24 * inn + 0.12 * _s(0.30, HIT_T, st) * (1.0 - _s(0.40, 0.60, st)) - 0.08 * kick
					tall += 0.09 * inn - 0.09 * kick
					go = -0.24 * size * kick
					about = feet_z.y
		"hurt":
			var k := exp(-st * 6.5)
			go = -0.20 * size * sin(minf(st / 0.12, 1.0) * PI * 0.5) * k * 1.4
			yaw = side * 0.34 * k * sin(minf(st / 0.08, 1.0) * PI * 0.5)
			roll = side * (0.24 * k + sin(st * 42.0) * 0.05 * k)
			pitch = -0.16 * k
			tall += -0.10 * k
			flash = maxf(flash, 0.55 * exp(-st * 12.0))
		"defeat":
			# the front legs give way, then it rolls onto its side and bounces once
			var k1 := _s(0.0, 0.30, st)
			var k2 := _s(0.22, 0.74, st)
			var bo := absf(sin(clampf((st - 0.70) / 0.26, 0.0, 1.0) * PI)) * 0.06 * size
			pitch = 0.26 * k1 * (1.0 - k2)
			roll = side * 1.42 * k2 * k2
			go = 0.10 * size * k1
			up = bo + (wide - hc * cos(1.42)) * k2 * k2
			tall += -0.10 * k1 * (1.0 - k2)
		"special":
			# it rears, shakes itself and roars; then two little jumps
			var u := clampf(st / 1.8, 0.0, 1.0)
			var re3 := _s(0.0, 0.16, u) * (1.0 - _s(0.46, 0.58, u))
			pitch = -0.52 * re3
			roll = sin(st * 21.0) * 0.045 * re3
			var j := clampf((u - 0.58) / 0.42, 0.0, 1.0) * 2.0
			up = 0.17 * size * absf(sin(j * PI))
			tall += 0.05 * re3 - 0.08 * (1.0 - absf(sin(j * PI))) * _s(0.58, 0.62, u) * (1.0 - _s(0.95, 1.0, u))
			about = feet_z.y
	if kick > 0.004:
		pitch -= 0.22 * kick
		go -= 0.12 * size * kick
		tall -= 0.09 * kick
		kick *= exp(-delta * 9.0)
	else:
		kick = 0.0
	if flash > 0.0 or _hit > 0.0:
		_hit = flash if flash > 0.01 else 0.0
		for m: ShaderMaterial in skin_mats:
			m.set_shader_parameter("hit", _hit)
		flash = 0.0 if _hit == 0.0 else flash * exp(-delta * 9.0)
	# (it turns around the point on the ground)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	var ground := Vector3(0.0, 0.0, about)
	var mid := Vector3(body_rest.x, hc * tall, body_rest.z)
	body.basis = b * Basis.from_scale(Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall)))
	body.position = ground + b * (mid - ground) + Vector3(sidew, up, go)
	_up = up


static func _ease_in(x: float) -> float:
	return x * x * (3.0 - 2.0 * x) * 0.4 + x * 0.6


func _turn(names: Array, axis: Vector3, a: float) -> void:
	if absf(a) < 0.002:
		return
	for i: int in names:
		_q[i] = Quaternion(axis, a) * _q[i]


func _bones() -> void:
	var n := skel.get_bone_count()
	if _q.size() != n:
		_q.resize(n)
		_r.resize(n)
		for i in n:
			_r[i] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
	_q.fill(Quaternion.IDENTITY)
	var busy := state in ["attack", "special"]
	var still := (1.0 - mv) * (0.0 if state == "defeat" else 1.0)
	var lp := loop > 0.0
	var alive := 1.0 - (smoothstep(0.0, 1.0, state_t) if state == "defeat" else 0.0)
	# always, with the steps, wings, standing, grazing, lifted feet, swimming, resting, hopping, looking
	var ks: Array = [alive, mv, alive * (1.6 if busy else 1.0), still, 0.0, mv, (0.45 + 0.55 * mv) * alive, 0.0, 0.0, still * 0.7]
	for pt: Array in parts:
		var fm: FaunaModel = pt[0]
		var mp: PackedInt32Array = pt[1]
		var st: PackedInt32Array = pt[2]
		var only: bool = pt[3]
		if fm.groups.is_empty():
			Fauna._sort_osc(fm)
		for mode in 10:
			var k: float = ks[mode]
			if k < 0.004:
				continue
			var steps := mode == 1 or mode == 5
			var tt := gt if steps else t * (1.7 if busy and mode == 2 else 1.0)
			for o: Array in fm.groups[mode]:
				var b: int = o[0]
				if st.has(b) != only:
					continue
				var a: float = o[2]
				if mode == 5:
					a *= maxf(0.0, sin(tt * (turns(o[3]) if lp and not steps else float(o[3])) + float(o[4]))) * k
				else:
					a *= sin(tt * (turns(o[3]) if lp and not steps else float(o[3])) + float(o[4])) * k
				var i := mp[b]
				_q[i] = _q[i] * Quaternion(o[1], a)
	_fight()
	for i in n:
		skel.set_bone_pose_rotation(i, _r[i] * _q[i])
	if soles.is_empty() or state == "defeat":
		return
	# (however it bends and turns: its lowest foot stands on the ground, or as high as it jumps)
	var tf := body.transform * (skel.get_parent() as Node3D).transform
	var low := INF
	for s: Array in soles:
		low = minf(low, (tf * (skel.get_bone_global_pose(s[0]) * (s[1] as Vector3))).y)
	body.position.y += clampf(_up - low, -0.6, 0.6)


## Head, neck, legs and tail in a fight. (+ around RIGHT: the head goes down, a leg goes back)
func _fight() -> void:
	var st := state_t
	var hp := 0.0                    # head and neck
	var hy := look.x * 0.5 * (1.0 - mv) if state in ["idle", "walk"] else 0.0
	var np := 0.0
	var fu := 0.0                    # front legs, their lower half
	var fl := 0.0
	var hu := 0.0                    # hind legs
	var hl := 0.0
	var ty := 0.0                    # tail: sideways, up
	var tp := 0.0
	var split := 0.0                 # one front leg more than the other
	match state:
		"attack":
			match how:
				"pounce":
					var cr := _s(0.0, 0.16, st) * (1.0 - _s(0.18, 0.26, st))
					var air := _s(0.19, 0.27, st) * (1.0 - _s(HIT_T, 0.46, st))
					fu = 0.35 * cr - 1.25 * air
					fl = -0.75 * cr + 0.55 * air
					hu = -0.40 * cr + 0.95 * air
					hl = 0.65 * cr - 0.35 * air
					np = -0.30 * cr - 0.35 * air
					hp = 0.40 * cr - 0.45 * _s(0.22, 0.31, st) * (1.0 - _s(0.31, HIT_T, st)) + 0.75 * _s(0.32, HIT_T, st) * (1.0 - _s(0.46, 0.66, st))
					tp = 0.55 * air
				"slam":
					var re := _s(0.0, 0.24, st) * (1.0 - _s(0.26, HIT_T, st))
					fu = -1.05 * re + sin(st * 34.0) * 0.18 * re
					fl = 1.05 * re
					split = 0.35 * re * side
					hu = 0.62 * re
					hl = -0.10 * re
					np = 0.42 * re
					hp = -0.55 * re + 0.35 * _s(0.30, HIT_T, st) * (1.0 - _s(0.45, 0.7, st))
					tp = -0.30 * re
				"ram":
					var low := _s(0.0, 0.14, st) * (1.0 - _s(0.42, 0.75, st))
					var scr := _s(0.0, 0.05, st) * (1.0 - _s(0.13, 0.18, st))
					np = 0.62 * low
					hp = 0.42 * low - 0.75 * _s(HIT_T - 0.01, HIT_T + 0.07, st) * (1.0 - _s(0.50, 0.80, st))
					fu = -0.45 * scr * absf(sin(st * 42.0))
					split = 0.45 * scr
					var run := _s(0.16, 0.24, st) * (1.0 - _s(HIT_T, 0.44, st))
					fu += sin(st * 48.0) * 0.80 * run
					hu = -sin(st * 48.0) * 0.75 * run
					fl = 0.45 * run
					hl = 0.40 * run
					tp = 0.45 * low
				"whip":
					var sp := _s(0.13, 0.24, st) * (1.0 - _s(0.48, 0.70, st))
					ty = -side * 0.85 * sp + side * 0.6 * _s(0.0, 0.12, st) * (1.0 - _s(0.13, 0.22, st))
					tp = 0.40 * sp
					hy = -side * 0.55 * sp
					fu = -0.35 * sp
					hu = 0.30 * sp
				"shake":
					var wi := _s(0.0, 0.20, st) * (1.0 - _s(0.21, 0.31, st))
					var hold := _s(0.27, HIT_T, st) * (1.0 - _s(0.68, 0.90, st))
					np = -0.55 * wi + 0.42 * hold
					hp = -0.40 * wi + 0.30 * hold
					hy = sin((st - HIT_T) * 38.0) * 0.62 * hold * _s(HIT_T, HIT_T + 0.04, st)
					fu = 0.25 * hold - 0.15 * wi
					hu = 0.35 * hold
					ty = -sin((st - HIT_T) * 38.0) * 0.3 * hold
				"hop":
					var air2 := sin(clampf((st - 0.14) / 0.46, 0.0, 1.0) * PI)
					fu = -0.75 * air2
					fl = 0.95 * air2
					hu = 0.65 * air2
					hl = 0.25 * air2
					np = -0.42 * _s(0.10, 0.27, st) * (1.0 - _s(0.29, HIT_T, st)) + 0.35 * _s(0.30, HIT_T, st) * (1.0 - _s(0.44, 0.70, st))
					hp = np
					tp = 0.5 * air2
				"stamp":
					var re2 := _s(0.0, 0.25, st) * (1.0 - _s(0.27, HIT_T, st))
					fu = -0.85 * re2
					fl = 0.95 * re2
					split = 0.3 * re2 * side
					hu = 0.42 * re2
					np = 0.10 * re2 - 0.20 * _s(0.30, HIT_T, st) * (1.0 - _s(0.42, 0.65, st))
					hp = -0.42 * re2 + 0.20 * _s(0.30, HIT_T, st) * (1.0 - _s(0.42, 0.65, st))
				_:
					var inn := _s(0.0, 0.27, st) * (1.0 - _s(0.29, HIT_T, st))
					var out := _s(0.30, HIT_T, st) * (1.0 - _s(0.42, 0.72, st))
					np = -0.62 * inn + 0.42 * out
					hp = -0.35 * inn + 0.05 * out
					fu = -0.18 * out + 0.14 * inn
					hu = 0.24 * out
					tp = 0.45 * inn - 0.25 * out
		"hurt":
			var k := exp(-st * 5.5)
			hp = -0.45 * k
			hy = side * 0.55 * k + sin(st * 30.0) * 0.14 * k
			np = -0.25 * k
			fu = -0.30 * k
			fl = 0.35 * k
			split = 0.4 * k
			ty = side * 0.5 * k
		"defeat":
			var k1 := _s(0.0, 0.30, st)
			var k2 := _s(0.25, 0.80, st)
			fu = -0.60 * k1 + 0.95 * k2
			fl = 1.25 * k1 - 0.75 * k2
			hu = -0.35 * k2
			hl = 0.55 * k2
			np = 0.30 * k1 - 0.15 * k2
			hp = 0.35 * k1
			hy = -side * 0.35 * k2
			tp = -0.45 * k2
		"special":
			var u := clampf(st / 1.8, 0.0, 1.0)
			var re3 := _s(0.0, 0.16, u) * (1.0 - _s(0.46, 0.58, u))
			fu = -0.85 * re3 + sin(st * 17.0) * 0.22 * re3
			fl = 0.85 * re3
			split = sin(st * 17.0) * 0.3 * re3
			hu = 0.42 * re3
			np = -0.10 * re3
			hp = -0.55 * re3
			hy = sin(st * 21.0) * 0.28 * re3
			tp = 0.55 * _s(0.0, 0.2, u) * (1.0 - _s(0.9, 1.0, u))
			ty = sin(st * 13.0) * 0.45 * _s(0.5, 0.65, u) * (1.0 - _s(0.92, 1.0, u))
	var neck: Array = rig.get("neck", [])
	if neck.is_empty():
		hp += np
	else:
		_turn(neck, Vector3.RIGHT, np / neck.size())
		_turn(neck, Vector3.UP, hy * 0.4 / neck.size())
	if head_bone >= 0:
		_q[head_bone] = Quaternion(Vector3.UP, hy) * Quaternion(Vector3.RIGHT, hp) * _q[head_bone]
	var ful: Array = rig.get("fu", [])
	for i in ful.size():
		_turn([ful[i]], Vector3.RIGHT, fu * (1.0 + (split if i % 2 == 0 else -split)))
	_turn(rig.get("fl", []), Vector3.RIGHT, fl)
	_turn(rig.get("hu", []), Vector3.RIGHT, hu)
	_turn(rig.get("hl", []), Vector3.RIGHT, hl)
	var tl: Array = rig.get("tail", [])
	if not tl.is_empty():
		_turn(tl, Vector3.UP, ty * 1.6 / tl.size())
		_turn(tl, Vector3.RIGHT, tp * 1.6 / tl.size())
