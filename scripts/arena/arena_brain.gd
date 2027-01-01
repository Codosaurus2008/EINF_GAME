class_name ArenaBrain
extends RefCounted
## What a creature nobody steers does in a battle. It knows only what its side can see, and plays by the
## same rules as you. Four to six times a second it decides, and it acts with every step:
##   WHO     the enemy that is near, weak, already hunted by others, and whose veil it can tear
##   WHERE   it looks at the places around it and takes the best: in reach, out of the other enemies'
##           sight, behind something while it has nothing to shoot, from another side than its friends
##   WHEN    hurt: away and behind cover until the wounds have closed - unless one more hit wins
##   HOW     it aims where the other will be, and steps out of the way of what flies towards it
## skill 0 .. 1: how quickly it reacts and how well it aims (never how much it can do)

var sim: ArenaSim
var f: ArenaSim.Fighter
var skill := 0.9
var target := -1
var mode := "fight"                  # fight, hide, join, seek
var goal := Vector2.ZERO
var way := PackedVector2Array()
var way_i := 0
var think_t := 0.0
var strafe := 1.0
var strafe_t := 0.0
var known := {}                      # enemy -> [where it was last seen, when]
var stuck := 0.0
var last_pos := Vector2.ZERO
var aim_off := 0.0
var aim_t := 0.0
var leader := -1                     # the creature the player steers: its friends stay near it
var wish := -1                       # and go for the one it fights with
var care := 1.0                      # (how early it runs away)
var near := false                    # called: it stays close to the leader


func step(dt: float) -> void:
	think_t -= dt
	strafe_t -= dt
	aim_t -= dt
	if think_t <= 0.0:
		think_t = lerpf(0.30, 0.17, skill) * sim.rng.randf_range(0.85, 1.15)
		_look()
		_who()
		_where()
	if aim_t <= 0.0:
		aim_t = 0.35
		aim_off = sim.rng.randfn(0.0, lerpf(0.16, 0.035, skill))
	if strafe_t <= 0.0:
		strafe_t = sim.rng.randf_range(0.5, 1.3)
		strafe = -strafe if sim.rng.randf() < 0.7 else strafe
	_walk(dt)
	_shoot()
	_strength()


func _enemy() -> ArenaSim.Fighter:
	if target < 0 or not sim.fighters[target].alive:
		return null
	return sim.fighters[target]


func _seen(o: ArenaSim.Fighter) -> bool:
	return known.has(o.idx) and sim.time - float(known[o.idx][1]) < 0.4


func _spot(o: ArenaSim.Fighter) -> Vector2:
	return o.pos if _seen(o) else Vector2(known[o.idx][0]) if known.has(o.idx) else o.pos


# ------------------------------------------------------------------ who
func _look() -> void:
	for o in sim.fighters:
		if o.team == f.team:
			continue
		if not o.alive:
			known.erase(o.idx)
		elif sim.sees(f.team, o):
			known[o.idx] = [o.pos, sim.time]


func _who() -> void:
	var best := -INF
	var was := target
	target = -1
	var hunted: Dictionary = sim.heat.get(f.team, {})
	for o in sim.fighters:
		if o.team == f.team or not o.alive or not known.has(o.idx):
			continue
		var d := f.pos.distance_to(_spot(o))
		var s := -d * 0.16
		s += (1.0 - (o.hp + o.shield) / o.max_hp) * 1.3
		if o.hp + o.shield < f.dmg * 1.6:
			s += 1.0
		if d < f.far and sim.map.clear(f.pos, _spot(o)):
			s += 1.1
		s += minf(2.0, float(hunted.get(o.idx, 0)) - (1.0 if was == o.idx else 0.0)) * 0.35
		if o.veil != "":
			if o.torn > 0.5:
				s += 1.2
			elif f.els.has(o.veil):
				s += 1.0
			else:
				s -= 1.3
		if o.hyper_t > 0.5:
			s -= 0.5
		if o.stun_t > 0.2:
			s += 0.8
		if was == o.idx:
			s += 0.5
		if wish == o.idx:
			s += 0.8
		if not _seen(o):
			s -= 1.5 + (sim.time - float(known[o.idx][1])) * 0.3
		if s > best:
			best = s
			target = o.idx


# ------------------------------------------------------------------ where
## How dangerous it is to stand at p: the enemies who can hit that place
func _danger(p: Vector2, but := -1) -> float:
	var s := 0.0
	for o in sim.fighters:
		if o.team == f.team or not o.alive or o.idx == but or not known.has(o.idx):
			continue
		var q := _spot(o)
		var d := p.distance_to(q)
		if d < o.far + 1.0 and (bool(ArenaSim.ATTACK[o.kind].get("lob", false)) or sim.map.clear(q, p)):
			s += 1.0 + (0.5 if o.hyper_t > 0.0 else 0.0) + (0.4 if d < 4.0 else 0.0)
	return s


func _where() -> void:
	var o := _enemy()
	var share := (f.hp + f.shield) / f.max_hp
	var friends := 0
	var foes := 0
	var mid := Vector2.ZERO
	for e in sim.fighters:
		if not e.alive or e.idx == f.idx:
			continue
		if e.team == f.team:
			mid += e.pos
			if e.pos.distance_to(f.pos) < 8.0:
				friends += 1
		elif known.has(e.idx) and _spot(e).distance_to(f.pos) < 10.0:
			foes += 1
	var others := sim.alive(f.team) - 1
	if others > 0:
		mid /= others
	# run away? Not if the other falls first, not in a hypercharge, not at the very end
	var wins: bool = o != null and _seen(o) and (o.hp + o.shield) * (0.3 if not sim.tears(f, o) else 1.0) < f.dmg * f.ammo * 0.8 and share > 0.12
	if mode == "hide":
		if share > 0.74 or (share > 0.5 and foes <= friends and f.ammo > 2.5) or sim.time > ArenaSim.NIGHT_END:
			mode = "fight"
	elif share < (0.30 + 0.10 * maxi(0, foes - friends - 1)) * care and not wins and f.hyper_t <= 0.0 and sim.time < ArenaSim.NIGHT_END \
			and not f.u.get("boss", false):
		mode = "hide"
	if mode != "hide":
		if o == null:
			mode = "seek"
		elif others > 0 and foes >= friends + 3 and f.hyper_t <= 0.0 and share < 0.9:
			mode = "join"
		else:
			mode = "fight"
	if f.u.get("boss", false) and mode == "join":
		mode = "fight"
	var anchor := Vector2.INF
	if leader >= 0 and sim.fighters[leader].alive and leader != f.idx:
		anchor = sim.fighters[leader].pos
	if mode == "seek":
		# nobody in sight: with the others to the middle, and look into the bushes on the way
		var to := Vector2.ZERO
		if sim.time > 8.0 or f.pos.length() < 3.0:
			var k := int(sim.time / 3.0) + f.idx
			to = Vector2.from_angle(k * 2.4) * (6.5 if k % 2 == 0 else 3.0)
		if anchor != Vector2.INF:
			to = anchor + Vector2.from_angle(f.idx * 2.1) * 2.5
		_go(sim.map.free_near(to, f.r))
		return
	var tp := _spot(o) if o != null else Vector2.ZERO
	var lob := bool(ArenaSim.ATTACK[f.kind].get("lob", false))
	# the distance it likes: a little further than the other can shoot, if it can
	var want := f.far * 0.80
	if o != null and f.far > o.far + 0.7:
		want = minf(f.far * 0.93, o.far + 0.8)
	if o != null and (o.stun_t > 0.4 or wins or f.hyper_t > 0.0 or o.hp + o.shield < f.dmg):
		want *= 0.62
	if f.kind == "pebble" or f.kind == "sun":
		want *= 0.72                    # (a fan hits best from near)
	var best := -INF
	var best_p := f.pos
	var lim := sim.light() - 0.8
	var now := _danger(f.pos)
	for i in 26:
		var p := f.pos
		if i > 0:
			var reach := 2.2 if i < 10 else 5.5 if i < 21 else 9.0
			p = f.pos + Vector2.from_angle(sim.rng.randf() * TAU) * sim.rng.randf_range(0.8, reach)
		if i >= 23 and o != null:
			p = tp + (f.pos - tp).normalized().rotated(sim.rng.randf_range(-1.3, 1.3)) * want
		var c := ArenaMap.cell(p)
		if not ArenaMap.inside(c) or sim.map.solid(c):
			continue
		var s := -p.distance_to(f.pos) * 0.10
		if p.length() > lim:
			s -= 5.0
		for z: Dictionary in sim.zones:
			if int(z["team"]) != f.team and p.distance_to(z["pos"]) < float(z["r"]) + 0.4:
				s -= 2.5
		for e in sim.fighters:
			if e.alive and e.team == f.team and e.idx != f.idx and e.pos.distance_to(p) < 1.9:
				s -= 0.6
		if anchor != Vector2.INF:
			s -= maxf(0.0, p.distance_to(anchor) - (2.5 if near else 7.5)) * (0.9 if near else 0.25)
		if mode == "hide":
			s -= _danger(p) * 1.6
			for e in sim.fighters:
				if e.alive and e.team != f.team and known.has(e.idx):
					s += minf(9.0, p.distance_to(_spot(e))) * 0.16
			if sim.map.bushy(p):
				s += 0.7
			s -= p.distance_to(mid) * 0.05 if others > 0 else 0.0
		elif mode == "join":
			s -= p.distance_to(mid) * 0.30
			s -= _danger(p) * 0.8
		else:
			var d := p.distance_to(tp)
			s -= absf(d - want) * (0.42 if d > want else 0.30)
			var sees := lob or sim.map.clear(p, tp, 0.15)
			if f.ammo >= 1.0 or f.hyper_t > 0.0:
				s += 1.7 if sees else 0.0
			else:
				s += 0.2 if sees else 0.9 * care   # nothing to shoot with: behind something
			s -= (_danger(p, target) if now > 0.0 or i > 20 else 0.0) * 0.55 * care
			# not from the same side as the others: the enemy cannot hide from both
			for e in sim.fighters:
				if e.alive and e.team == f.team and e.idx != f.idx and e.brain != null and e.brain.target == target and d > 0.5:
					var a := absf((p - tp).angle_to(e.pos - tp))
					if a < 0.5:
						s -= 0.35
					elif a > 1.0 and a < 2.6:
						s += 0.15
			if not _seen(o) and sim.map.bushy(p):
				s += 0.3
		if s > best:
			best = s
			best_p = p
	# far from the fight: straight there (the places around it do not lead round a big rock)
	if mode == "fight" and f.pos.distance_to(tp) > want + 4.0 and not near:
		best_p = sim.map.free_near(tp + (f.pos - tp).normalized() * want, f.r)
	elif mode == "fight" and not lob and f.ammo >= 1.0 and not sim.map.clear(f.pos, tp, 0.15) and not sim.map.clear(best_p, tp, 0.15):
		best_p = tp
	_go(best_p)


func _go(p: Vector2) -> void:
	goal = p
	way = sim.map.way(f.pos, p, f.r * 0.8)
	way_i = 0


# ------------------------------------------------------------------ moving
func _walk(dt: float) -> void:
	var dir := Vector2.ZERO
	while way_i < way.size() and f.pos.distance_to(way[way_i]) < 0.25:
		way_i += 1
	if way_i < way.size():
		dir = (way[way_i] - f.pos).normalized()
	elif mode == "fight" and _enemy() != null:
		# it has arrived: it does not stand still, somebody is aiming at it
		var to := (_spot(_enemy()) - f.pos).normalized().orthogonal() * strafe
		if sim.map.walk_clear(f.pos, f.pos + to * 0.9, f.r * 0.8):
			dir = to * 0.85
		else:
			strafe = -strafe
	# out of the way of what is coming
	var away := Vector2.ZERO
	var late := lerpf(0.26, 0.09, skill)
	for s in sim.shots:
		if s.src.team == f.team or s.age < late or s.hit.has(f.idx):
			continue
		if s.lob:
			var d := f.pos - s.to
			if d.length() < s.area + f.r + 0.25 and s.left / s.v < 0.9:
				away += (d.normalized() if d.length() > 0.1 else dir.orthogonal()) * 1.6
			continue
		var rel := f.pos - s.pos
		var along := rel.dot(s.dir)
		if along < 0.0 or along > minf(s.left + 0.6, s.v * 0.65):
			continue
		var off := rel - s.dir * along
		var gap := s.r + f.r + 0.22 - off.length()
		if gap <= 0.0:
			continue
		var side := off.normalized() if off.length() > 0.08 else s.dir.orthogonal() * strafe
		if not sim.map.walk_clear(f.pos, f.pos + side * 0.7, f.r * 0.8):
			side = -side
		away += side * (1.0 + gap)
	for z: Dictionary in sim.zones:
		if int(z["team"]) != f.team:
			var dz: Vector2 = f.pos - Vector2(z["pos"])
			if dz.length() < float(z["r"]) + f.r:
				away += dz.normalized() * 1.2 if dz.length() > 0.1 else Vector2.RIGHT
	if away != Vector2.ZERO:
		dir = (dir * 0.35 + away.limit_length(1.5)).limit_length(1.0)
	# caught somewhere: another way
	if dir != Vector2.ZERO and f.pos.distance_to(last_pos) < 0.25 * f.speed * dt:
		stuck += dt
		if stuck > 0.35:
			stuck = 0.0
			think_t = 0.0
			dir = Vector2.from_angle(sim.rng.randf() * TAU)
	else:
		stuck = 0.0
	last_pos = f.pos
	f.go = dir


# ------------------------------------------------------------------ shooting
## Where o will be when something with speed v arrives
func _lead(o: ArenaSim.Fighter, v: float) -> Vector2:
	var p := _spot(o)
	var vel := o.vel * lerpf(0.55, 0.92, skill)
	if o.stun_t > 0.1:
		vel = Vector2.ZERO
	for i in 3:
		var t := f.pos.distance_to(p) / v
		p = _spot(o) + vel * t
	return p


func _shoot() -> void:
	f.fire = false
	var o := _enemy()
	if o == null:
		f.aim = f.go * 3.0 if f.go != Vector2.ZERO else f.aim
		return
	var a: Dictionary = ArenaSim.ATTACK[f.kind]
	var p := _lead(o, float(a["v"]))
	var d := f.pos.distance_to(p)
	f.aim = (p - f.pos).rotated(aim_off)
	if not _seen(o) or f.ammo < 1.0 or f.wait > 0.0:
		return
	var lob := bool(a.get("lob", false))
	if d > f.far * (0.97 if f.ammo > 2.2 else 0.90) + (float(a.get("area", 0.0)) * 0.5):
		return
	if not lob and not sim.map.clear(f.pos, p, minf(0.3, float(a["r"]))):
		# (a shot that breaks cover may go through it to somebody right behind)
		if not (bool(a.get("breaks", false)) and f.ammo > 2.0 and sim.map.at(sim.map.first_stop(f.pos, p)) == ArenaMap.COVER):
			return
	# the last shot is kept for somebody who is near or nearly done
	if f.ammo < 1.9 and mode == "hide" and d > 4.0:
		return
	if not sim.tears(f, o) and f.ammo < 2.5 and d > 5.0:
		return
	f.fire = true


# ------------------------------------------------------------------ strengths
func _strength() -> void:
	var o := _enemy()
	if o == null or not _seen(o):
		return
	var d := f.pos.distance_to(o.pos)
	if f.hyper >= 1.0 and f.hybrid() and d < f.far and mode != "hide" and sim.map.clear(f.pos, o.pos) and (f.hp / f.max_hp > 0.35 or d < 4.0) \
			and o.hp > f.dmg * 0.8:
		f.aim = o.pos - f.pos
		f.use_hyper = true
		return
	if f.power < 1.0 or f.leap.size() > 0:
		return
	var use := false
	var at := o.pos
	match f.power_el():
		"pebble":
			# between itself and what shoots at it: when it has to get away or has nothing left
			use = d > 3.2 and d < 9.0 and sim.map.clear(f.pos, o.pos) and (mode == "hide" or f.ammo < 0.9) or (d < 2.6 and o.hp < f.dmg * 0.7)
		"glacia":
			var n := 0
			for e in sim.fighters:
				if e.alive and e.team != f.team and e.pos.distance_to(f.pos) < 3.5:
					n += 1
			use = n >= 2 or (n == 1 and (o.hp < f.dmg * 3.0 or f.hp < f.max_hp * 0.5 or f.ammo >= 2.0))
		"mycelia":
			at = _lead(o, 13.0)
			use = d < 8.6
		"aquora":
			var need := 0.0
			for e in sim.fighters:
				if e.alive and e.team == f.team and e.pos.distance_to(f.pos) < 5.8:
					need += 1.0 - e.hp / e.max_hp
			use = need > 0.75 or (1.0 - f.hp / f.max_hp) > 0.55 or (d < 3.0 and f.ammo < 1.0)
		"verdis":
			if mode == "hide":
				at = f.pos + (f.pos - o.pos).normalized() * 7.0
				use = d < 6.0
			else:
				at = o.pos + o.vel * 0.3
				use = d < 7.6 and d > 2.0 and (o.hp + o.shield < f.dmg * 3.2 or o.stun_t > 0.3) and _danger(o.pos, o.idx) < 1.5 and f.hp > f.max_hp * 0.4
		"ferrum":
			at = _lead(o, 17.0)
			use = d < 11.0 and (o.vel.length() < 2.5 or d < 6.0 or not sim.map.clear(f.pos, o.pos))
		"voltara":
			use = d < 9.0
		"solara":
			at = o.pos + o.vel * 0.05
			use = d < 12.0
		"sun":
			use = d < 7.0
	if use:
		f.aim = at - f.pos
		f.use_power = true
