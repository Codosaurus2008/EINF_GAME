class_name ArenaSim
extends RefCounted
## (Jan 1) THE BATTLE YOU FIGHT YOURSELF. One combat seen from above, without any picture: creatures that
## run, aim and shoot freely between rocks, bushes and water. You steer one of them (the screen fills in
## what you press), the others think for themselves (ArenaBrain) - on both sides with the same rules.
##
## Lengths are metres, x to the right, y towards the viewer: your team comes from below (y > 0), the Umbra
## from above.
## EVERY CREATURE has a magazine of three attacks that refills, and
##   its STRENGTH (power): filled by hitting; one big thing its element can do, a hybrid takes turns
##   HYPERCHARGE (hyper): only hybrids; for some seconds faster and stronger, and all its strengths at once
##   ARMOUR (gear): one piece made on the ship, see GEAR
##   a VEIL (only the Umbra): shots do little to them until somebody with the right element tears it

const MAGAZINE := 3.0
const RADIUS := 0.55
const HP_SCALE := 10.0               # (only to have nice numbers)
const HIT := 1.45                    # how hard attacks are compared to the old board
const CALM := 3.0                    # s without a fight, then wounds close
const REST_HEAL := 0.13              # share of the health a second
const NIGHT_AT := 55.0               # from then on the light shrinks to the middle ...
const NIGHT_END := 85.0              # ... until here
const NIGHT_HURT := 0.07             # share of the health a second in the dark
const MAX_TIME := 120.0
const VEIL_LETS := 0.32              # so much of a hit gets through a veil
const VEIL_TORN := 5.5               # s it stays torn after a hit with its element
const BUSH_SEE := 2.7                # from so near one sees into a bush
const SCRAP_TIME := 8.0              # s a wall of scrap stands
const BEND := 1.5                    # rad/s the shots of the steered creature bend towards whom it aims at
const HYPER_TIME := 4.0              # s, and one more for every element

## The attacks: n shots in a fan (rad), or one after the other (burst); range m, v m/s, r half width,
## share of the attack per shot; lob: over everything, lands in an area; through: goes on behind a creature
const ATTACK := {
	"pebble": {"n": 3, "fan": 0.34, "range": 7.0, "v": 14.0, "r": 0.24, "share": 0.46},
	"glacia": {"n": 1, "range": 7.6, "v": 17.0, "r": 0.36, "share": 1.18, "slow": 0.25},
	"mycelia": {"n": 1, "range": 7.8, "v": 12.5, "r": 0.3, "share": 1.2, "lob": true, "area": 1.7},
	"aquora": {"n": 1, "range": 7.4, "v": 13.0, "r": 0.62, "share": 0.95, "through": true},
	"verdis": {"n": 3, "burst": 0.09, "range": 8.6, "v": 21.0, "r": 0.2, "share": 0.38},
	"ferrum": {"n": 1, "range": 9.2, "v": 16.0, "r": 0.34, "share": 1.0, "breaks": true},
	"voltara": {"n": 1, "range": 8.2, "v": 28.0, "r": 0.24, "share": 0.78},
	"solara": {"n": 1, "range": 9.6, "v": 40.0, "r": 0.16, "share": 0.60, "through": true},
	"sun": {"n": 5, "fan": 0.8, "range": 8.8, "v": 13.0, "r": 0.3, "share": 0.42},
}

## The strengths you use yourself: name, what it does, how far it is aimed (0 = around itself)
const POWER := {
	"pebble": {"name": "Scrap wall", "desc": "Throws up a wall of scrap in front of it. It stops shots until it breaks.", "aim": 3.2},
	"glacia": {"name": "Ice burst", "desc": "Everybody near it freezes for a moment, and it gets a shield of ice.", "aim": 0.0},
	"mycelia": {"name": "Spore cloud", "desc": "A cloud of poison where you aim: it hurts and slows everybody in it.", "aim": 8.5},
	"aquora": {"name": "Spring tide", "desc": "Heals itself and its friends near it, and washes the others away.", "aim": 0.0},
	"verdis": {"name": "Leap", "desc": "Jumps where you aim, over every obstacle. Its next attack hits twice as hard.", "aim": 7.5},
	"ferrum": {"name": "Siege shot", "desc": "One huge shot. It goes through walls and bursts at the first creature.", "aim": 13.0},
	"voltara": {"name": "Thunder chain", "desc": "Lightning that jumps from one to the next, up to five of them.", "aim": 9.0},
	"solara": {"name": "Sunray", "desc": "A ray of light straight through walls and everybody in the line.", "aim": 13.0},
	"sun": {"name": "Flares", "desc": "A ring of fire in every direction.", "aim": 0.0},
}

## The armour, one piece per planet: name, what it does
const GEAR := {
	"pebble": {"name": "Scrap plates", "desc": "Begins every combat with a shield of 25% of its health"},
	"glacia": {"name": "Ice mail", "desc": "Takes 15% less damage; whoever hits it from near is slowed"},
	"mycelia": {"name": "Spore coat", "desc": "When it is badly hurt, a cloud of spores bursts out (once per combat)"},
	"aquora": {"name": "Tide belt", "desc": "Heals 1.5% of its health every second, also in the middle of a fight"},
	"verdis": {"name": "Leaf cloak", "desc": "12% faster, and nobody sees it in tall grass until they nearly touch it"},
	"ferrum": {"name": "Forge harness", "desc": "+18% attack, and its shots break cover"},
	"voltara": {"name": "Storm coil", "desc": "Its strength fills up 40% faster"},
	"solara": {"name": "Sun mirror", "desc": "Hypercharge fills up 40% faster and lasts two seconds longer"},
}


class Fighter:
	extends RefCounted
	var u: Dictionary
	var idx := 0
	var team := 0
	var alive := true
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO          # how it really moves (m/s, smoothed: others aim with it)
	var push := Vector2.ZERO         # thrown back
	var face := Vector2.UP
	var hp := 100.0
	var max_hp := 100.0
	var shield := 0.0
	var dmg := 10.0                  # one whole attack
	var speed := 3.4
	var reload := 1.2
	var far := 7.0                   # how far its attack goes
	var r := 0.55
	var ammo := 3.0
	var wait := 0.0                  # s until the next attack can leave
	var els: Array = []
	var kind := "pebble"             # the attack
	var fx := {}
	var gear := ""
	var power := 0.0                 # 0 .. 1
	var turn := 0                    # whose turn it is: the element of the next strength
	var hyper := 0.0
	var hyper_t := 0.0
	var queue: Array = []            # strengths still to come in a hypercharge [element, s]
	var slow := 0.0
	var slow_t := 0.0
	var stun_t := 0.0
	var dots: Array = []             # [dps, s, source]
	var calm := 10.0
	var seen := 0.0                  # s it can still be seen although it is in a bush
	var ambush := true               # its next attack hits twice as hard
	var heal_t := 3.0
	var leap: Array = []             # [from, to, s so far, s in all]
	var burst: Array = []            # shots of a burst still to come [s, direction, share]
	var veil := ""
	var torn := 0.0
	var coat := true
	var phase := 1
	var dealt := 0.0                 # damage done in this combat
	var downs := 0
	var brain: ArenaBrain = null
	# what it wants to do right now (the keys of the player, or its brain)
	var go := Vector2.ZERO
	var aim := Vector2.RIGHT         # from itself to the point aimed at
	var fire := false
	var use_power := false
	var use_hyper := false

	func hybrid() -> bool:
		return els.size() > 1

	func power_el() -> String:
		return str(els[turn % els.size()])


class Shot:
	extends RefCounted
	var id := 0
	var src: Fighter
	var el := ""
	var pos := Vector2.ZERO
	var from := Vector2.ZERO
	var dir := Vector2.RIGHT
	var v := 10.0
	var left := 7.0
	var r := 0.2
	var dmg := 10.0
	var crit := false
	var lob := false
	var to := Vector2.ZERO
	var area := 0.0
	var through := false
	var breaks := false
	var siege := false
	var slow := 0.0
	var age := 0.0
	var hit := {}
	var done := false
	var seek: Fighter = null         # (Jan 2) the shots of the creature you steer bend a little towards this one


var map := ArenaMap.new()
var fighters: Array[Fighter] = []
var shots: Array[Shot] = []
var zones: Array = []                # {"pos", "r", "t", "dps", "team", "src", "el"}
var events: Array = []
var time := 0.0
var winner := -1
var field := {}
var rng := RandomNumberGenerator.new()
var shot_id := 0
var burn_tick := 0.0
var night_at := NIGHT_AT
var heat := {}                       # team -> who its bots go for together: idx -> how many
var wanted: Fighter = null           # whom the steered creature aims at (see ArenaAim)
var scrap: Array = []                # walls of scrap: [cell, what was there, s left]


## mine, theirs: [[unit, Vector2i place on the board], ...]; plan: which arena
func setup(mine: Array, theirs: Array, conditions: Dictionary, plan: int, skill := 0.9, ally_skill := 0.9) -> void:
	field = conditions
	map.setup(plan)
	rng.randomize()
	for w: Array in mine:
		_enter(w[0], w[1], 0)
	for w: Array in theirs:
		_enter(w[0], w[1], 1)
	for i in fighters.size():
		fighters[i].idx = i
	_spread(0)
	_spread(1)
	_conditions()
	for f in fighters:
		var b := ArenaBrain.new()
		b.sim = self
		b.f = f
		b.skill = ally_skill if f.team == 0 else skill
		b.strafe = 1.0 if rng.randf() < 0.5 else -1.0
		b.think_t = rng.randf() * 0.25
		f.brain = b
		f.shield += f.max_hp * float(f.fx.get("shield", 0.0))
		if f.u.get("boss", false):
			night_at = NIGHT_AT + 25.0


func _enter(u: Dictionary, cell: Vector2i, team: int) -> void:
	var f := Fighter.new()
	var st := Game.unit_stats(u)
	f.u = u
	f.team = team
	f.els = (u["species"] as Array).duplicate()
	f.kind = str(f.els[f.els.size() - 1])
	var a: Dictionary = ATTACK[f.kind]
	f.max_hp = float(st["hp"]) * HP_SCALE
	f.hp = f.max_hp
	f.dmg = float(st["atk"]) * HP_SCALE * HIT
	f.reload = float(st["cd"]) * 1.15
	f.speed = 3.35 + 0.32 * (float(st["speed"]) - 2.0)
	f.far = float(a["range"])
	for t in u.get("traits", []):
		if str(t) == "peak":
			f.far += 0.8
	for s in u["strengths"]:
		var d: Dictionary = Game.STRENGTHS[s]
		f.fx[d["fx"]] = float(f.fx.get(d["fx"], 0.0)) + Game.strength_value(s, f.els.size())
	CatchTraits.apply_fx(u, f.fx)
	f.veil = str(u.get("veil", ""))
	f.gear = str(u.get("gear", Game.gear_of(u)))
	match f.gear:
		"pebble":
			f.fx["shield"] = float(f.fx.get("shield", 0.0)) + 0.25
		"glacia":
			f.fx["armor"] = float(f.fx.get("armor", 0.0)) + 0.15
		"aquora":
			f.fx["regen"] = float(f.fx.get("regen", 0.0)) + 0.015
		"verdis":
			f.speed *= 1.12
		"ferrum":
			f.dmg *= 1.18
	if u.get("boss", false):
		f.r = 0.95
		f.speed = 2.7
	f.pos = place(cell)
	f.face = Vector2.UP if team == 0 else Vector2.DOWN
	f.aim = f.face * 4.0
	fighters.append(f)


## Where a creature stands when a combat begins. cell: column 0 .. 7 from left to right; row 0 .. 3 for the
## team above (3 = in front), 4 .. 7 for the one below (4 = in front)
static func place(cell: Vector2i) -> Vector2:
	var x := (cell.x - (Game.BOARD_COLS - 1) * 0.5) * (ArenaMap.W * ArenaMap.TILE - 3.4) / (Game.BOARD_COLS - 1)
	var edge := ArenaMap.H * ArenaMap.TILE * 0.5
	var back := edge - 0.85
	var front := edge - ArenaMap.ZONE * ArenaMap.TILE + 0.45
	var half := Game.BOARD_ROWS / 2
	if cell.y >= half:
		return Vector2(x, lerpf(front, back, (cell.y - half) / float(half - 1)))
	return Vector2(x, -lerpf(back, front, cell.y / float(half - 1)))


## Nobody begins inside a rock or inside somebody else
func _spread(team: int) -> void:
	for it in 12:
		for f in fighters:
			if f.team != team:
				continue
			for o in fighters:
				if o.team == team and o.idx != f.idx:
					var d := f.pos - o.pos
					if d.length() < 1.5:
						f.pos += (d.normalized() if d.length() > 0.01 else Vector2.DOWN) * 0.5
			f.pos = map.free_near(f.pos, f.r)


## Team bonuses, weather, time of day (the same table as before, see BattleField)
func _conditions() -> void:
	var l: Array = []
	for f in fighters:
		l.append({"u": f.u, "team": f.team, "hp": f.hp, "max_hp": f.max_hp, "atk": f.dmg, "fx": f.fx})
	for team in 2:
		var kinds := {}
		for f in fighters:
			if f.team == team:
				for e: String in f.els:
					kinds[e] = true
		for i in fighters.size():
			if fighters[i].team == team and fighters[i].fx.has("synergy"):
				l[i]["atk"] *= 1.0 + float(fighters[i].fx["synergy"]) * kinds.size()
	BattleField.apply(l, field)
	for i in fighters.size():
		fighters[i].max_hp = l[i]["max_hp"]
		fighters[i].hp = l[i]["hp"]
		fighters[i].dmg = l[i]["atk"]


## The numbers of a creature as the pages show them: health, attack, s per attack, reach (m), speed (m/s)
static func sheet(u: Dictionary) -> Dictionary:
	var st := Game.unit_stats(u)
	var els: Array = u["species"]
	return {"hp": float(st["hp"]) * HP_SCALE, "atk": float(st["atk"]) * HP_SCALE * HIT, "every": float(st["cd"]) * 1.15,
		"far": float(ATTACK[str(els[els.size() - 1])]["range"]), "speed": 3.35 + 0.32 * (float(st["speed"]) - 2.0)}


# ------------------------------------------------------------------ questions
func alive(team: int) -> int:
	var n := 0
	for f in fighters:
		if f.alive and f.team == team:
			n += 1
	return n


## Does team see this creature?
func sees(team: int, f: Fighter) -> bool:
	if f.team == team or f.seen > 0.0 or not map.bushy(f.pos) or not f.leap.is_empty():
		return true
	var near := 1.4 if f.gear == "verdis" else BUSH_SEE
	for o in fighters:
		if o.alive and o.team == team and o.pos.distance_squared_to(f.pos) < near * near:
			return true
	return false


## How far the light still reaches from the middle
func light() -> float:
	if time < night_at:
		return 99.0
	return lerpf(18.5, 4.2, clampf((time - night_at) / (NIGHT_END - NIGHT_AT), 0.0, 1.0))


func tears(f: Fighter, o: Fighter) -> bool:
	return o.veil == "" or o.torn > 0.0 or f.els.has(o.veil)


## The speed right now
func pace(f: Fighter) -> float:
	var s := f.speed
	if f.slow_t > 0.0:
		s *= 1.0 - f.slow
	if f.hyper_t > 0.0:
		s *= 1.25
	return s


# ------------------------------------------------------------------ one step
func step(dt: float) -> void:
	if winner != -1:
		return
	time += dt
	heat = {0: {}, 1: {}}
	for f in fighters:
		if f.alive and f.brain != null and f.brain.target >= 0:
			heat[f.team][f.brain.target] = int(heat[f.team].get(f.brain.target, 0)) + 1
	for f in fighters:
		if f.alive and f.brain != null:
			f.brain.step(dt)
	for f in fighters:
		if f.alive:
			_status(f, dt)
	for f in fighters:
		if f.alive:
			_act(f, dt)
	_apart()
	_fly(dt)
	_zones(dt)
	_end()


func _status(f: Fighter, dt: float) -> void:
	f.slow_t = maxf(0.0, f.slow_t - dt)
	f.stun_t = maxf(0.0, f.stun_t - dt)
	f.torn = maxf(0.0, f.torn - dt)
	f.seen = maxf(0.0, f.seen - dt)
	f.hyper_t = maxf(0.0, f.hyper_t - dt)
	f.calm += dt
	if f.calm > 4.0 or (f.calm > 1.5 and map.bushy(f.pos)):
		f.ambush = true
	f.wait = maxf(0.0, f.wait - dt)
	var quick := 1.0 + float(f.fx.get("haste", 0.0)) + (0.5 if f.hyper_t > 0.0 else 0.0)
	f.ammo = minf(MAGAZINE, f.ammo + dt * quick / f.reload)
	f.power = minf(1.0, f.power + dt * 0.012)
	for d: Array in f.dots:
		d[1] -= dt
		_hurt(d[2], f, float(d[0]) * dt, true)
		if not f.alive:
			return
	f.dots = f.dots.filter(func(d: Array) -> bool: return float(d[1]) > 0.0)
	var heal := f.max_hp * float(f.fx.get("regen", 0.0)) * dt
	if f.calm > CALM and time < NIGHT_END:
		heal += f.max_hp * REST_HEAL * dt * (0.5 if f.u.get("boss", false) else 1.0)
	f.hp = minf(f.max_hp, f.hp + heal)
	if f.fx.has("heal_ally"):
		f.heal_t -= dt
		if f.heal_t <= 0.0:
			f.heal_t = 3.0
			var who: Fighter = null
			var low := 0.97
			for o in fighters:
				if o.alive and o.team == f.team and o.hp / o.max_hp < low and o.pos.distance_to(f.pos) < 8.0:
					low = o.hp / o.max_hp
					who = o
			if who != null:
				_heal(who, f.dmg * float(f.fx["heal_ally"]))
	if f.pos.length() > light() or BattleField.burn_rate(field, {"u": f.u}) > 0.0:
		var share := NIGHT_HURT if f.pos.length() > light() else 0.0
		share += BattleField.burn_rate(field, {"u": f.u})
		_hurt(null, f, f.max_hp * share * dt, true)
	if f.u.get("boss", false) and f.alive:
		_boss(f, dt)


func _act(f: Fighter, dt: float) -> void:
	# a hypercharge calls one strength after the other
	if not f.queue.is_empty():
		f.queue[0][1] -= dt
		if float(f.queue[0][1]) <= 0.0:
			var q: Array = f.queue.pop_front()
			_power(f, str(q[0]))
	if not f.leap.is_empty():
		f.leap[2] += dt
		var k := minf(1.0, float(f.leap[2]) / float(f.leap[3]))
		f.pos = (f.leap[0] as Vector2).lerp(f.leap[1], k)
		f.vel = ((f.leap[1] as Vector2) - (f.leap[0] as Vector2)) / float(f.leap[3])
		if k >= 1.0:
			f.leap = []
			f.pos = map.free_near(f.pos, f.r)
			f.ambush = true
			_area(f, f.pos, 1.9, f.dmg * 1.1, "verdis")
			events.append({"type": "land", "pos": f.pos, "el": "verdis", "r": 1.9, "idx": f.idx})
		return
	for b: Array in f.burst:
		b[0] -= dt
		if float(b[0]) <= 0.0:
			_shoot(f, b[1], float(b[2]), bool(b[3]), float(b[4]))
	f.burst = f.burst.filter(func(b: Array) -> bool: return float(b[0]) > 0.0)
	var was := f.pos
	if f.stun_t <= 0.0:
		var g := f.go.limit_length(1.0)
		if g.length() > 0.05 or f.push.length() > 0.1:
			f.pos = map.slide(f.pos, g * pace(f) * dt + f.push * dt, f.r * 0.8)
			# (Jan 2) you run straight into a rock: it goes around it by itself, if that is not far
			if f.brain == null and g.length() > 0.3 and f.pos.distance_to(was) < 0.4 * pace(f) * g.length() * dt:
				f.pos = map.slide(f.pos, map.around(f.pos, g.normalized(), f.r * 0.8) * pace(f) * dt, f.r * 0.8)
		if f.aim.length() > 0.05 and (f.fire or f.wait > 0.0 or f.burst.size() > 0):
			f.face = f.aim.normalized()
		elif g.length() > 0.1:
			f.face = g.normalized()
		elif f.brain == null and f.aim.length() > 0.3:
			f.face = f.aim.normalized()
		if f.use_hyper and f.hyper >= 1.0 and f.hybrid():
			_charge(f)
		if f.use_power and f.power >= 1.0 and f.queue.is_empty():
			f.power = 0.0
			var el := f.power_el()
			f.turn += 1
			f.hyper = minf(1.0, f.hyper + 0.34)
			_power(f, el)
		if f.fire and f.ammo >= 1.0 and f.wait <= 0.0 and f.leap.is_empty():
			_attack(f)
	elif f.push.length() > 0.1:
		f.pos = map.slide(f.pos, f.push * dt, f.r * 0.8)
	f.push = f.push.move_toward(Vector2.ZERO, 26.0 * dt)
	f.vel = f.vel.lerp((f.pos - was) / maxf(dt, 0.0001), minf(1.0, dt * 9.0))
	f.use_power = false
	f.use_hyper = false


## Nobody stands inside somebody else
func _apart() -> void:
	for i in fighters.size():
		var a := fighters[i]
		if not a.alive or not a.leap.is_empty():
			continue
		for j in range(i + 1, fighters.size()):
			var b := fighters[j]
			if not b.alive or not b.leap.is_empty():
				continue
			var d := b.pos - a.pos
			var l := d.length()
			var want := (a.r + b.r) * 0.92
			if l < want:
				var n := d / l if l > 0.01 else Vector2.DOWN
				# (friends step aside for the one you steer, they do not push it around)
				var k := 0.5
				if a.team == b.team and (a.brain == null) != (b.brain == null):
					k = 0.0 if a.brain == null else 1.0
				a.pos = map.push_out(a.pos - n * (want - l) * k, a.r * 0.8)
				b.pos = map.push_out(b.pos + n * (want - l) * (1.0 - k), b.r * 0.8)


# ------------------------------------------------------------------ attacks
func _attack(f: Fighter) -> void:
	var a: Dictionary = ATTACK[f.kind]
	f.ammo -= 1.0
	f.wait = 0.34
	f.calm = 0.0
	f.seen = 1.0
	var share := float(a["share"])
	if f.fx.has("first_strike") and f.ambush:
		share *= 2.0
		events.append({"type": "text", "idx": f.idx, "text": "Ambush!", "color": "#c5d487", "own": true})
	f.ambush = false
	var crit := rng.randf() < float(f.fx.get("crit", 0.0))
	if crit:
		share *= 2.0
	var dir := f.aim.normalized() if f.aim.length() > 0.05 else f.face
	var dist := clampf(f.aim.length(), 1.2, f.far)
	events.append({"type": "attack", "idx": f.idx})
	var n := int(a["n"])
	for i in n:
		var d := dir.rotated((i - (n - 1) * 0.5) * float(a["fan"]) / maxf(1.0, n - 1)) if a.has("fan") and n > 1 else dir
		if a.has("burst") and i > 0:
			f.burst.append([float(a["burst"]) * i, d, share, crit, dist])
		else:
			_shoot(f, d, share, crit, dist)


func _shoot(f: Fighter, dir: Vector2, share: float, crit: bool, dist: float) -> Shot:
	var a: Dictionary = ATTACK[f.kind]
	var s := Shot.new()
	shot_id += 1
	s.id = shot_id
	s.src = f
	s.el = f.kind
	s.dir = dir
	s.pos = f.pos + dir * (f.r + 0.1)
	s.from = s.pos
	s.v = float(a["v"])
	s.left = f.far - f.r
	s.r = float(a["r"])
	s.crit = crit
	s.dmg = f.dmg * share * (1.25 if f.hyper_t > 0.0 else 1.0)
	s.through = bool(a.get("through", false))
	s.breaks = bool(a.get("breaks", false)) or f.gear == "ferrum"
	s.slow = float(a.get("slow", 0.0))
	if a.has("lob"):
		s.lob = true
		s.area = float(a["area"])
		s.to = f.pos + dir * dist
		s.left = s.pos.distance_to(s.to)
	elif f.brain == null and wanted != null and absf(dir.angle_to(wanted.pos - f.pos)) < 0.25:
		s.seek = wanted
	shots.append(s)
	events.append({"type": "shot", "shot": s})
	return s


func _fly(dt: float) -> void:
	for s in shots:
		s.age += dt
		if s.lob:
			var m := minf(s.v * dt, s.left)
			s.pos += s.dir * m
			s.left -= m
			if s.left <= 0.001:
				s.done = true
				events.append({"type": "burst", "pos": s.to, "el": s.el, "r": s.area})
				for o in fighters:
					if o.alive and o.team != s.src.team and o.leap.is_empty() and o.pos.distance_to(s.to) < s.area + o.r * 0.6:
						_hit(s.src, o, s.dmg, s.crit, s.slow)
			continue
		if s.seek != null and s.seek.alive and not s.hit.has(s.seek.idx):
			var off := s.dir.angle_to(s.seek.pos - s.pos)
			if absf(off) < 1.2:
				s.dir = s.dir.rotated(clampf(off, -BEND * dt, BEND * dt))
		var go := minf(s.v * dt, s.left)
		var n := maxi(1, ceili(go / 0.35))
		for i in n:
			s.pos += s.dir * (go / n)
			var c := ArenaMap.cell(s.pos)
			if map.opaque(c) and not s.siege:
				s.done = true
				_chip(c, 1.0 if not s.breaks else 9.0, s.dmg / maxf(1.0, s.src.dmg))
				events.append({"type": "stop", "pos": s.pos, "el": s.el})
			elif map.opaque(c):
				_chip(c, 99.0, 1.0)
				s.done = not ArenaMap.inside(c)
			if s.done:
				break
			for o in fighters:
				if not o.alive or o.team == s.src.team or s.hit.has(o.idx) or not o.leap.is_empty():
					continue
				if o.pos.distance_squared_to(s.pos) < (o.r + s.r) * (o.r + s.r):
					s.hit[o.idx] = true
					if s.siege:
						s.done = true
						_area(s.src, s.pos, 2.5, s.dmg, s.el)
						events.append({"type": "burst", "pos": s.pos, "el": s.el, "r": 2.5, "big": true})
					else:
						_hit(s.src, o, s.dmg, s.crit, s.slow)
						if not s.through:
							s.done = true
							break
			if s.done:
				break
		s.left -= go
		if s.left <= 0.001 and not s.done:
			s.done = true
			if s.siege:
				_area(s.src, s.pos, 2.5, s.dmg, s.el)
				events.append({"type": "burst", "pos": s.pos, "el": s.el, "r": 2.5, "big": true})
			else:
				events.append({"type": "fizzle", "pos": s.pos, "el": s.el})
	shots = shots.filter(func(s: Shot) -> bool: return not s.done)


## A piece of cover takes a hit
func _chip(c: Vector2i, k: float, share: float) -> void:
	if not ArenaMap.inside(c) or (map.at(c) == ArenaMap.WALL and k < 50.0):
		return
	var i := c.y * ArenaMap.W + c.x
	map.hp[i] -= k * clampf(share, 0.2, 2.0)
	if map.hp[i] <= 0.0 or k >= 50.0:
		var under := ArenaMap.FREE
		for w: Array in scrap:
			if w[0] == c:
				under = int(w[1])           # (the grass is still there)
		map.put(c, under)
		events.append({"type": "broken", "cell": c})
	else:
		events.append({"type": "chipped", "cell": c})


func _area(src: Fighter, at: Vector2, r: float, dmg: float, el: String, stun := 0.0) -> int:
	var n := 0
	for o in fighters:
		if o.alive and o.team != src.team and o.leap.is_empty() and o.pos.distance_to(at) < r + o.r * 0.5:
			_hit(src, o, dmg, false, 0.0, el)
			if stun > 0.0 and o.alive:
				o.stun_t = maxf(o.stun_t, stun * (0.4 if o.u.get("boss", false) else 1.0))
			n += 1
	return n


## A direct hit with everything the elements of src add to it
func _hit(src: Fighter, o: Fighter, dmg: float, crit: bool, slow: float, _el := "") -> void:
	if rng.randf() < minf(0.4, float(o.fx.get("dodge", 0.0))):
		events.append({"type": "text", "idx": o.idx, "text": "missed", "color": "#8fd0c8"})
		return
	if o.veil != "" and src.els.has(o.veil):
		if o.torn <= 0.0:
			events.append({"type": "torn", "idx": o.idx})
		o.torn = VEIL_TORN
	if src.fx.has("pierce"):
		dmg *= 1.0 + float(src.fx["pierce"])
	_hurt(src, o, dmg, false, crit)
	if not o.alive:
		return
	if slow > 0.0:
		o.slow = slow
		o.slow_t = maxf(o.slow_t, 1.2)
	if o.gear == "glacia" and src.pos.distance_to(o.pos) < 3.2:
		src.slow = 0.35
		src.slow_t = 1.5
	for q: String in ["poison", "burn"]:
		if src.fx.has(q):
			o.dots = o.dots.filter(func(d: Array) -> bool: return not (d[2] == src and str(d[3]) == q and float(d[1]) < 1.2))
			if o.dots.size() < 8:
				o.dots.append([dmg * float(src.fx[q]) / 3.0, 3.0, src, q])
	if src.fx.has("chain"):
		var near: Fighter = null
		var best := 3.6
		for e in fighters:
			if e.alive and e.team == o.team and e.idx != o.idx and e.pos.distance_to(o.pos) < best:
				best = e.pos.distance_to(o.pos)
				near = e
		if near != null:
			events.append({"type": "zap", "a": o.idx, "b": near.idx})
			_hurt(src, near, dmg * float(src.fx["chain"]), true)


func _hurt(src: Fighter, o: Fighter, dmg: float, soft: bool, crit := false) -> void:
	if not o.alive:
		return
	if src == null or not src.fx.has("pierce"):
		dmg *= 1.0 - minf(0.6, float(o.fx.get("armor", 0.0)))
	if o.hyper_t > 0.0:
		dmg *= 0.8
	if src != null and o.veil != "" and o.torn <= 0.0:
		dmg *= VEIL_LETS
	var gone := dmg
	if o.shield > 0.0:
		var a := minf(o.shield, dmg)
		o.shield -= a
		dmg -= a
	o.hp -= dmg
	if src != null:
		o.calm = 0.0
		if not soft:
			o.seen = maxf(o.seen, 0.6)
		src.dealt += gone
		var full := gone / maxf(1.0, src.dmg)
		src.power = minf(1.0, src.power + full * 0.20 * (1.4 if src.gear == "voltara" else 1.0))
		if src.hyper_t <= 0.0:
			src.hyper = minf(1.0, src.hyper + full * 0.085 * (1.4 if src.gear == "solara" else 1.0))
	events.append({"type": "dmg", "idx": o.idx, "amount": gone, "crit": crit, "soft": soft, "veiled": src != null and o.veil != "" and o.torn <= 0.0, "src": src.idx if src != null else -1})
	if o.gear == "mycelia" and o.coat and o.hp < o.max_hp * 0.5 and o.hp > 0.0:
		o.coat = false
		_cloud(o, o.pos)
	if o.hp <= 0.0:
		o.hp = 0.0
		o.alive = false
		o.vel = Vector2.ZERO
		if src != null:
			src.downs += 1
		events.append({"type": "death", "idx": o.idx, "src": src.idx if src != null else -1})


func _heal(o: Fighter, amount: float) -> void:
	var was := o.hp
	o.hp = minf(o.max_hp, o.hp + amount)
	if o.hp - was > 1.0:
		events.append({"type": "heal", "idx": o.idx, "amount": o.hp - was})


# ------------------------------------------------------------------ the strengths
func _charge(f: Fighter) -> void:
	f.hyper = 0.0
	f.hyper_t = HYPER_TIME + f.els.size() + (2.0 if f.gear == "solara" else 0.0)
	f.ammo = MAGAZINE
	f.queue = []
	for i in f.els.size():
		f.queue.append([f.els[i], 0.10 + (0.45 if i > 0 else 0.0)])
	events.append({"type": "hyper", "idx": f.idx})


func _cloud(f: Fighter, at: Vector2) -> void:
	zones.append({"pos": at, "r": 2.5, "t": 5.0, "dps": f.dmg * 0.42, "src": f, "team": f.team, "el": "mycelia", "tick": 0.0})
	events.append({"type": "cloud", "zone": zones[zones.size() - 1]})


func _power(f: Fighter, el: String) -> void:
	if not f.alive:
		return
	f.calm = 0.0
	f.seen = 1.2
	var p: Dictionary = POWER[el]
	var d := f.dmg * (1.25 if f.hyper_t > 0.0 else 1.0)
	var dir := f.aim.normalized() if f.aim.length() > 0.05 else f.face
	var at := f.pos + dir * clampf(f.aim.length(), 1.5, maxf(1.5, float(p["aim"])))
	f.face = dir
	events.append({"type": "power", "idx": f.idx, "el": el, "at": at})
	match el:
		"pebble":
			# a wall across the way, two tiles in front
			var side := dir.orthogonal()
			for k: float in [0.0, -1.0, 1.0, -2.0, 2.0]:
				var q := f.pos + dir * (2.3 - absf(k) * 0.15) + side * k * ArenaMap.TILE
				var c := ArenaMap.cell(q)
				if absf(k) > 1.5 and f.els.size() < 3:
					continue
				if not ArenaMap.inside(c) or not map.at(c) in [ArenaMap.FREE, ArenaMap.BUSH]:
					continue
				var taken := false
				for o in fighters:
					if o.alive and ArenaMap.middle(c).distance_to(o.pos) < ArenaMap.TILE * 0.6 + o.r:
						taken = true
						if o.team != f.team:
							o.push = dir * 9.0
							_hit(f, o, d * 0.8, false, 0.0)
				if not taken:
					scrap.append([c, map.at(c), SCRAP_TIME])
					map.put(c, ArenaMap.COVER)
					events.append({"type": "wall", "cell": c})
		"glacia":
			f.shield = maxf(f.shield, f.max_hp * 0.22)
			_area(f, f.pos, 3.7, d * 0.9, el, 1.2)
			events.append({"type": "ring", "pos": f.pos, "r": 3.7, "el": el})
		"mycelia":
			_cloud(f, at)
		"aquora":
			for o in fighters:
				if o.alive and o.pos.distance_to(f.pos) < 6.0:
					if o.team == f.team:
						_heal(o, o.max_hp * 0.26)
					elif o.pos.distance_to(f.pos) < 4.5:
						o.push = (o.pos - f.pos).normalized() * 13.0
						_hit(f, o, d * 0.6, false, 0.3)
			events.append({"type": "ring", "pos": f.pos, "r": 6.0, "el": el})
		"verdis":
			var to := map.free_near(at, f.r)
			f.leap = [f.pos, to, 0.0, clampf(f.pos.distance_to(to) / 15.0, 0.22, 0.55)]
		"ferrum":
			var s := Shot.new()
			shot_id += 1
			s.id = shot_id
			s.src = f
			s.el = el
			s.dir = dir
			s.pos = f.pos + dir * (f.r + 0.1)
			s.from = s.pos
			s.v = 17.0
			s.left = float(p["aim"])
			s.r = 0.5
			s.dmg = d * 2.0
			s.siege = true
			s.seek = wanted if f.brain == null else null
			shots.append(s)
			events.append({"type": "shot", "shot": s})
		"voltara":
			var last: Fighter = null
			var done := {}
			var here := at
			var reach := 4.5
			var pts: Array = [f.idx]
			for j in 5:
				var best := reach
				var who: Fighter = null
				for o in fighters:
					if o.alive and o.team != f.team and not done.has(o.idx) and o.pos.distance_to(here) < best and o.pos.distance_to(f.pos) < 16.0:
						best = o.pos.distance_to(here)
						who = o
				if who == null:
					break
				done[who.idx] = true
				last = who
				here = who.pos
				reach = 5.0
				pts.append(who.idx)
				_hit(f, who, d * 1.25 * pow(0.9, j), false, 0.0)
				if who.alive:
					who.stun_t = maxf(who.stun_t, 0.45)
			if last == null:
				f.power = maxf(f.power, 0.5)
			events.append({"type": "chain", "idx": f.idx, "ids": pts, "at": at})
		"solara":
			var e := f.pos + dir * float(p["aim"])
			for o in fighters:
				if o.alive and o.team != f.team and o.leap.is_empty():
					var q := Geometry2D.get_closest_point_to_segment(o.pos, f.pos, e)
					if q.distance_to(o.pos) < 0.55 + o.r:
						_hit(f, o, d * 1.7, true, 0.0)
			events.append({"type": "ray", "idx": f.idx, "from": f.pos + dir * f.r, "to": e, "el": el})
		"sun":
			for i in 12:
				var s := _shoot(f, Vector2.from_angle(i / 12.0 * TAU + time), 0.6, false, 8.0)
				s.el = "sun"


func _zones(dt: float) -> void:
	for z: Dictionary in zones:
		z["t"] -= dt
		z["tick"] += dt
		if float(z["tick"]) < 0.5:
			continue
		z["tick"] -= 0.5
		for o in fighters:
			if o.alive and o.team != int(z["team"]) and o.leap.is_empty() and o.pos.distance_to(z["pos"]) < float(z["r"]):
				var src: Fighter = z["src"]
				if o.veil != "" and src.els.has(o.veil):
					o.torn = maxf(o.torn, 1.0)
				_hurt(src, o, float(z["dps"]) * 0.5, true)
				o.slow = maxf(o.slow if o.slow_t > 0.0 else 0.0, 0.3)
				o.slow_t = maxf(o.slow_t, 0.7)
	for w: Array in scrap:
		w[2] -= dt
		if map.at(w[0]) != ArenaMap.COVER:
			w[2] = 0.0
		elif float(w[2]) <= 0.0:
			map.put(w[0], int(w[1]))
			events.append({"type": "broken", "cell": w[0]})
	scrap = scrap.filter(func(w: Array) -> bool: return float(w[2]) > 0.0)
	zones = zones.filter(func(z: Dictionary) -> bool: return float(z["t"]) > 0.0)


# ------------------------------------------------------------------ the Umbra Overlord
func _boss(f: Fighter, dt: float) -> void:
	var share := f.hp / f.max_hp
	if f.phase == 1 and share < 0.66:
		f.phase = 2
		f.shield += f.max_hp * 0.14
		f.veil = str(f.u.get("veil2", f.veil))
		f.torn = 0.0
		events.append({"type": "phase", "idx": f.idx, "text": "The Overlord puts on another veil"})
	elif f.phase == 2 and share < 0.33:
		f.phase = 3
		f.fx["haste"] = float(f.fx.get("haste", 0.0)) + 0.5
		f.dmg *= 1.15
		f.speed *= 1.15
		events.append({"type": "phase", "idx": f.idx, "text": "The Overlord is in a rage"})
	f.power = minf(1.0, f.power + dt * (0.06 + 0.05 * f.phase))


func _end() -> void:
	var a := alive(0)
	var b := alive(1)
	if b == 0 and a > 0:
		winner = 0
	elif a == 0:
		winner = 1
	elif time > MAX_TIME:
		winner = 0 if _share(0) > _share(1) else 1


func _share(team: int) -> float:
	var h := 0.0
	var m := 0.0
	for f in fighters:
		if f.team == team:
			h += maxf(0.0, f.hp)
			m += f.max_hp
	return h / maxf(1.0, m)
