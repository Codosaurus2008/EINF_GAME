class_name ArenaAim
extends RefCounted
## (Jan 2) The creature you steer aims by itself. You run and press attack; it looks for the one it can hit
## best, points at where that one will be, and waits with a shot that would only hit a rock. The same for
## its strengths: one press, and they go where they do the most.
##
## WHO: whoever it can hit from here, the nearest first; the one it is fighting already, a weak one and one
## whose veil it can tear count a little nearer. Whoever you point at with the mouse comes before everybody.

const NEAR := 3.5                    # so far beyond its reach somebody is still marked (come closer)
const POINT := 1.7                   # m around the mouse

var sim: ArenaSim
var target := -1
var ok := false                      # it can be hit from here
var crate := false                   # only a crate is in the way: the crate is shot


## How far an attack of f still hits o
static func reach(f: ArenaSim.Fighter, o: ArenaSim.Fighter) -> float:
	return f.far + o.r * 0.6 + float(ArenaSim.ATTACK[f.kind].get("area", 0.0)) * 0.5


func _free(f: ArenaSim.Fighter, p: Vector2) -> bool:
	var a: Dictionary = ArenaSim.ATTACK[f.kind]
	return bool(a.get("lob", false)) or sim.map.clear(f.pos, p, minf(0.25, float(a["r"])))


## Called for every picture. mouse: where it points (Vector2.INF: it has not been moved for a while)
func look(f: ArenaSim.Fighter, mouse: Vector2) -> void:
	var best := -INF
	var was := target
	target = -1
	ok = false
	crate = false
	for o in sim.fighters:
		if o.team == f.team or not o.alive or not sim.sees(f.team, o):
			continue
		var d := f.pos.distance_to(o.pos)
		var far := reach(f, o)
		if d > far + NEAR:
			continue
		var hits := d <= far and _free(f, o.pos)
		var s := -d * 0.35
		if hits:
			s += 6.0
		elif d <= far:
			s += 0.8
		if o.idx == was:
			s += 0.9
		if o.hp + o.shield < f.dmg * 0.8:
			s += 0.8
		if o.veil != "" and sim.tears(f, o):
			s += 0.7
		if f.go.length() > 0.3 and d > 0.1 and f.go.normalized().dot((o.pos - f.pos) / d) > 0.6:
			s += 0.6
		if mouse != Vector2.INF and mouse.distance_to(o.pos) < POINT:
			s += 9.0
		if s > best:
			best = s
			target = o.idx
			ok = hits
	if target >= 0 and not ok and f.pos.distance_to(sim.fighters[target].pos) <= reach(f, sim.fighters[target]):
		var c := sim.map.first_stop(f.pos, sim.fighters[target].pos)
		crate = c.x >= 0 and sim.map.at(c) == ArenaMap.COVER


func who() -> ArenaSim.Fighter:
	return sim.fighters[target] if target >= 0 and sim.fighters[target].alive else null


## Where o will be when something with speed v gets there
func lead(f: ArenaSim.Fighter, o: ArenaSim.Fighter, v: float) -> Vector2:
	if o.stun_t > 0.1 or not o.leap.is_empty():
		return o.pos
	var p := o.pos
	for i in 3:
		p = o.pos + o.vel * 0.95 * minf(0.8, f.pos.distance_to(p) / v)
	# (nobody runs into a rock)
	if not sim.map.walk_clear(o.pos, p, 0.3):
		p = o.pos.lerp(p, 0.4)
	return p


## From the creature to the point its attack goes to (ZERO = nobody there)
func attack(f: ArenaSim.Fighter) -> Vector2:
	var o := who()
	if o == null:
		return Vector2.ZERO
	var p := lead(f, o, float(ArenaSim.ATTACK[f.kind]["v"]))
	if ok and not _free(f, p):
		p = o.pos
	return p - f.pos


## The one a strength of this reach goes for (walls do not matter to most of them)
func _for(f: ArenaSim.Fighter, far: float) -> ArenaSim.Fighter:
	var o := who()
	if o != null and o.pos.distance_to(f.pos) < far:
		return o
	o = null
	var best := far
	for e in sim.fighters:
		if e.alive and e.team != f.team and sim.sees(f.team, e) and e.pos.distance_to(f.pos) < best:
			best = e.pos.distance_to(f.pos)
			o = e
	return o


## Where the strength of this element goes, from the creature. ZERO = it would be wasted here
func strength(f: ArenaSim.Fighter, el: String) -> Vector2:
	var ahead := f.go.normalized() if f.go.length() > 0.3 else f.face
	match el:
		"glacia", "aquora":
			return ahead                # (around itself: a shield of ice or a healing tide never hurts)
		"pebble":
			var w := _for(f, 11.0)
			return (w.pos - f.pos).normalized() * 3.0 if w != null else ahead * 3.0
		"verdis":
			# a leap goes where you run; standing or running towards somebody: onto them
			var v := _for(f, 8.0)
			if v != null and (f.go.length() < 0.3 or ahead.dot((v.pos - f.pos).normalized()) > 0.35):
				return v.pos + v.vel * 0.3 - f.pos
			return ahead * 7.0 if f.go.length() > 0.3 else Vector2.ZERO
		"mycelia":
			var m := _for(f, 9.8)
			return lead(f, m, 13.0) - f.pos if m != null else Vector2.ZERO
		"ferrum":
			var s := _for(f, 12.5)
			return lead(f, s, 17.0) - f.pos if s != null else Vector2.ZERO
		"voltara":
			var t := _for(f, 12.5)
			return t.pos - f.pos if t != null else Vector2.ZERO
		"solara":
			var r := _for(f, 13.0)
			return r.pos + r.vel * 0.05 - f.pos if r != null else Vector2.ZERO
		"sun":
			return ahead if _for(f, 9.0) != null else Vector2.ZERO
	return ahead
