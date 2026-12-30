class_name CrewBank
extends RefCounted
## (Dec 26) The living creatures of the army, ready before you need them. For a day they were shown as
## filmed 2D doubles: quick, but only as sharp and as fluid as the film (6 to 16 pictures per second).
## Now every creature is the real thing everywhere - in the hall, on the battlefield, on the little
## cards - and moves with every picture of the screen. What made that slow was building them the moment
## they were needed: so they are built ahead, one per quiet moment, and whoever is not on the screen
## any more waits here for the next time.

const MOST := 34                     # so many wait here at most

static var free := {}                # what it looks like -> [CreatureModel, ...]
static var count := 0
static var boxes := {}
static var wishes: Array = []        # [look, unit]
static var pause := 0.0
static var closed := false           # (out on a planet nobody needs them: they are let go)
static var rest := false             # (the camera is flying, a door is opening: not now)


## Same look, same body: any creature of its kind, tier and side will do
static func key_of(u: Dictionary) -> String:
	return "%s|%d|%s|%s" % [CreatureSpecies.look_key(u), CreatureSprites.tier_of(u), str(u.get("umbra", false)), BattleActors.role_of(u)]


## The animals all creatures are made of are read in the background
static func fetch() -> void:
	Fauna.preload_ids(parents())
	Chimera.fetch()


static func parents() -> Array:
	var ids := {}
	for p: String in CreatureSpecies.ALL:
		for q: String in (CreatureSpecies.ALL[p]["parts"] as Dictionary).values():
			if q != "":
				ids[q.get_slice("*", 0)] = true
	return ids.keys()


## A creature, standing still at the origin. (It belongs to you until you give it back)
static func take(u: Dictionary) -> CreatureModel:
	var k := key_of(u)
	var l: Array = free.get(k, [])
	while not l.is_empty():
		var m: Variant = l.pop_back()
		count -= 1
		if is_instance_valid(m):
			return m
	return _make(k, u)


static func has(u: Dictionary) -> bool:
	return not (free.get(key_of(u), []) as Array).is_empty()


static func _make(k: String, u: Dictionary) -> CreatureModel:
	var t0 := Time.get_ticks_usec()
	var m := CreatureForge.build(u["species"], int(u.get("id", 0)), bool(u.get("umbra", false)), CreatureSprites.tier_of(u), AnimalTraits.dna_of(u), BattleActors.role_of(u))
	m.set_meta("bank", k)
	# (how big it is: measured once for every look, that reads every point of the body)
	if boxes.is_empty():
		boxes = Chimera.known("box").duplicate()
	if boxes.has(k):
		m.set_meta("box", boxes[k][0])
		m.set_meta("reach", boxes[k][1])
	else:
		var host := CreatureSprites.inst()
		if host.is_inside_tree():
			host.add_child(m)
			boxes[k] = [CreatureStage.bounds(m), float(m.get_meta("reach", 0.7))]
			host.remove_child(m)
	Prof.took("creature %s" % str(u["species"]), t0)
	return m


static func give(n: Node) -> void:
	var m := n as CreatureModel
	if m == null or not is_instance_valid(m):
		return
	if m.get_parent() != null:
		m.get_parent().remove_child(m)
	if not m.has_meta("bank") or count >= MOST or closed:
		m.queue_free()
		return
	for g: Variant in m.get_meta("unshaded", []):
		if is_instance_valid(g):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	m.set_meta("unshaded", [])
	m.at_rest()
	Chimera.outline(m, Color.TRANSPARENT)
	var k := str(m.get_meta("bank"))
	if not free.has(k):
		free[k] = []
	(free[k] as Array).append(m)
	count += 1


## These will be needed soon
static func wish(units: Array) -> void:
	var need := {}
	for u: Dictionary in units:
		var k := key_of(u)
		need[k] = int(need.get(k, 0)) + 1
		var there := (free.get(k, []) as Array).size()
		for w: Array in wishes:
			if w[0] == k:
				there += 1
		if there < int(need[k]):
			wishes.append([k, u])


static func quiet() -> bool:
	return wishes.is_empty()


## One of them per quiet moment (called for every picture, CreatureSprites)
static func pump(delta: float) -> void:
	if wishes.is_empty() or rest:
		return
	pause -= delta
	if pause > 0.0:
		return
	if count >= MOST:
		wishes.clear()
		return
	if not Fauna.here(parents()) or not Chimera.fetched():
		pause = 0.1
		return
	var w: Array = wishes.pop_front()
	var t0 := Time.get_ticks_usec()
	give(_make(w[0], w[1]))
	pause = maxf(0.12, (Time.get_ticks_usec() - t0) / 1e6 * 8.0)


static func clear() -> void:
	for l: Array in free.values():
		for m: Variant in l:
			if is_instance_valid(m):
				(m as Node).free()
	free.clear()
	wishes.clear()
	count = 0
