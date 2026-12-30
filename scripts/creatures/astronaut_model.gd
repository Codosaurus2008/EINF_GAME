class_name AstronautModel
extends CreatureModel
## (Dec 24) You, on the battlefield: the space suit with the big repair hammer. Same moves as every
## fighter (walk, run, attack, hurt, special, defeat), posed on the joints of the suit.

const K := 1.36
var suit: Suit
var mallet: Node3D
var p := {}                      # joint -> the pose it is moving to


static func make(tier: int) -> AstronautModel:
	var m := AstronautModel.new()
	m.elements = ["pebble"]
	m.size = 1.35
	m.stride = 0.24
	m.suit = Suit.new()
	m.suit.build()
	m.suit.fp.free()
	m.set_meta("box", AABB(Vector3(-0.50, 0.0, -0.36), Vector3(1.0, 1.62, 0.72)))
	m.suit.scale = Vector3.ONE * K
	m.add_child(m.suit)
	m.mallet = Suit.hammer()
	m.mallet.scale = Vector3.ONE * (2.1 + 0.25 * tier)
	m.mallet.position = Vector3(0.017, -0.066, -0.10)
	m.suit.hand_r.add_child(m.mallet)
	for q: Array in [["curl", 1.45, 0.5], ["curl_i", 1.45, 0.4], ["curl_t", 0.9, 0.3]]:
		m.suit.mat_r.set_shader_parameter(str(q[0]), q[1])
		m.suit.mat_l.set_shader_parameter(str(q[0]), q[2])
	m.set_meta("roles", [["Body", ""]])
	m.suit._to(m.suit.fore_r, Vector3(-0.8, 0, 0), 1.0)
	return m


func _process(delta: float) -> void:
	t += delta
	state_t += delta
	var mv := 1.0 if state == "walk" else (1.6 if state == "run" else 0.0)
	gait += delta * TAU * maxf(step_speed, 0.6) * 0.55 * mv
	if state in ["attack", "hurt", "special"] and state_t > _duration(state):
		play("idle")
	if not is_visible_in_tree():
		return
	var s := sin(gait)
	var c := cos(gait)
	var go := minf(mv, 1.0)
	var br := sin(t * turns(1.9))
	var st := state_t
	# standing on guard: feet apart, the hammer over the shoulder; stepping swings legs and the free arm
	var hl := Vector3(-0.16 * (1.0 - go) - s * 0.62 * go, 0, 0.10 * (1.0 - go))
	var hr := Vector3(0.12 * (1.0 - go) + s * 0.62 * go, 0, -0.12 * (1.0 - go))
	var kl := 0.18 * (1.0 - go) + (0.15 + 0.95 * maxf(0.0, c)) * go
	var kr := 0.16 * (1.0 - go) + (0.15 + 0.95 * maxf(0.0, -c)) * go
	var to := Vector3(0.06 + 0.10 * go + br * 0.012, 0.22 * (1.0 - go) - s * 0.16 * go, 0)
	var hd := Vector3(-0.04, -0.16 * (1.0 - go) + sin(t * turns(0.7)) * 0.12, 0)
	var al := Vector3(-0.35 * (1.0 - go) + s * 0.5 * go, 0, 0.30)
	var ar := Vector3(-0.95 + br * 0.03 - s * 0.10 * go, 0, -0.32)
	var fl := Vector3(-0.75 - 0.2 * go, 0, 0)
	var fr := Vector3(-1.45, 0, 0)
	var y := Suit.L_LEG - 0.012 - absf(s) * 0.03 * go
	var fall := 0.0
	var k := minf(1.0, delta * 14.0)
	match state:
		"attack":
			var up := smoothstep(0.0, 0.26, st) * (1.0 - smoothstep(0.27, HIT_T, st))
			var hit := smoothstep(0.27, HIT_T, st) * (1.0 - smoothstep(0.55, 0.95, st))
			ar = ar.lerp(Vector3(-2.9, 0, -0.20), up).lerp(Vector3(-0.85, 0.0, 0.10), hit)
			fr = fr.lerp(Vector3(-0.9, 0, 0), up).lerp(Vector3(-0.10, 0, 0), hit)
			al = al.lerp(Vector3(-2.4, 0, -0.25), up).lerp(Vector3(-0.6, 0, -0.1), hit)
			to = to.lerp(Vector3(-0.28, 0.45, 0), up).lerp(Vector3(0.62, -0.35, 0), hit)
			hl = hl.lerp(Vector3(-0.75, 0, 0.1), hit)
			kl = lerpf(kl, 0.75, hit)
			hr = hr.lerp(Vector3(0.45, 0, -0.1), hit)
			y -= 0.05 * hit
			k = minf(1.0, delta * 26.0)
		"hurt":
			var h := exp(-st * 5.0)
			to += Vector3(-0.45, sin(st * 24.0) * 0.2, 0) * h
			hd += Vector3(-0.4, 0, 0) * h
			al = al.lerp(Vector3(-1.6, 0, 0.8), h)
		"special":
			var j := sin(clampf(st / 1.6, 0.0, 1.0) * PI)
			ar = ar.lerp(Vector3(-3.0, 0, -0.15), j)
			fr = fr.lerp(Vector3(-0.1, 0, 0), j)
			al = al.lerp(Vector3(-2.6, 0, 0.5), j)
			to.x -= 0.16 * j
			y += 0.10 * absf(sin(st * 9.0)) * j
		"defeat":
			fall = smoothstep(0.05, 0.9, st)
			al = al.lerp(Vector3(-0.4, 0, 1.2), fall)
			ar = ar.lerp(Vector3(-0.2, 0, -1.3), fall)
			fr = fr.lerp(Vector3(-0.3, 0, 0), fall)
			kl = lerpf(kl, 0.7, fall)
	suit._to(suit.leg_l, hl, k)
	suit._to(suit.leg_r, hr, k)
	suit._to(suit.shin_l, Vector3(kl, 0, 0), k)
	suit._to(suit.shin_r, Vector3(kr, 0, 0), k)
	suit._to(suit.foot_l, Vector3(-(hl.x + kl) * 0.8, 0, 0), k)
	suit._to(suit.foot_r, Vector3(-(hr.x + kr) * 0.8, 0, 0), k)
	suit._to(suit.torso, to, k)
	suit._to(suit.head, hd, k)
	suit._to(suit.arm_l, al, k)
	suit._to(suit.arm_r, ar, k)
	suit._to(suit.fore_l, fl, k)
	suit._to(suit.fore_r, fr, k)
	suit.hips.position = suit.hips.position.lerp(Vector3(0, y, 0), k)
	suit.rotation.x = -1.45 * fall
	suit.position = Vector3(0, 0.16 * fall, 0.25 * fall)
