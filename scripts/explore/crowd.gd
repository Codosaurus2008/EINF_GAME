class_name Crowd
extends RefCounted
## (Dec 26) Animals are solid for each other: nobody walks through anybody any more. Each one is two
## circles, one under its shoulders and one under its hips. Who is close to whom is looked up a few
## times a second; those pairs are kept apart in every picture: the lighter one makes room, one that
## rests or stands its ground makes less.

const LOOK := 0.35
const REACH := 46.0                  # (further away nobody sees it)

var world: SphereWorld
var pairs: Array = []
var wait := 0.0
var shoved := 0                      # (the test counts them)


func _init(w: SphereWorld) -> void:
	world = w


## [how far its two circles lie before and behind its middle, their radius, its height, its weight]
static func shape(w: Wildlife) -> Array:
	if not w.solid_as.is_empty():
		return w.solid_as
	var l := w.size * 1.15
	var b := w.size * 0.50
	var h := w.size * 1.1
	if w.fauna != null and w.fauna.solid != null and w.skel != null:
		var box := w.fauna.solid.get_aabb()
		var k := w.skel.global_basis.get_scale().y
		h = box.size.y * k
		l = box.size.z * k * 0.92
		# (wings, antlers and ears stick out: they may touch)
		b = minf(box.size.x * k, minf(l * 0.52, h * 0.75))
	b = maxf(minf(b, l), 0.05)
	w.solid_as = [maxf((l - b) * 0.5, 0.0), b * 0.5, h, maxf(l * b * h, 0.0001)]
	return w.solid_as


func step(delta: float) -> void:
	wait -= delta
	if wait <= 0.0:
		wait = LOOK
		_who_is_near()
	for q: Array in pairs:
		if is_instance_valid(q[0]) and is_instance_valid(q[1]):
			_apart(q[0], q[1], delta)


static func _counts(w: Variant) -> bool:
	if not is_instance_valid(w):
		return false
	var a := w as Wildlife
	return a.visible and not a.held and a.is_inside_tree() and not a.is_queued_for_deletion()


func _who_is_near() -> void:
	pairs.clear()
	var pp := world.player_pos()
	var l: Array = []
	for w: Variant in world.animals:
		if _counts(w) and (w as Wildlife).position.distance_squared_to(pp) < REACH * REACH:
			var s := shape(w)
			l.append([w, (w as Wildlife).position, float(s[0]) + float(s[1]) + 0.45 + (w as Wildlife).speed * 0.4])
	for i in l.size():
		var a: Array = l[i]
		var pa: Vector3 = a[1]
		for j in range(i + 1, l.size()):
			var r := float(a[2]) + float(l[j][2])
			if pa.distance_squared_to(l[j][1]) < r * r:
				pairs.append([a[0], l[j][0]])


func _apart(a: Wildlife, b: Wildlife, delta: float) -> void:
	if a.held or b.held:
		return
	var sa := shape(a)
	var sb := shape(b)
	var u := a.position.normalized()
	var d := a.position - b.position
	var up := d.dot(u)
	# one flies over the other, or stands on a rock above it
	if up > float(sb[2]) * 0.85 or -up > float(sa[2]) * 0.85:
		return
	d -= u * up
	var need := float(sa[1]) + float(sb[1])
	var most := need + float(sa[0]) + float(sb[0])
	if d.length_squared() > most * most:
		return
	var best := 0.0
	var way := Vector3.ZERO
	for i in 2:
		var pa := a.heading * (float(sa[0]) if i == 0 else -float(sa[0]))
		for j in 2:
			var v := d + pa - b.heading * (float(sb[0]) if j == 0 else -float(sb[0]))
			v -= u * v.dot(u)
			var n := v.length()
			if need - n > best:
				best = need - n
				way = v / n if n > 0.01 else a.heading.cross(u).normalized() * (1.0 if a.get_instance_id() > b.get_instance_id() else -1.0)
	if best <= 0.0:
		return
	shoved += 1
	# (two that stand in each other from the beginning slide apart, they don't jump. Everybody else just
	# can't go on)
	if best > need * 0.35:
		best = minf(best, (0.8 + best * 9.0) * delta)
	var wa := float(sa[3]) * _firm(a)
	var wb := float(sb[3]) * _firm(b)
	var k := wb / (wa + wb)
	_push(a, way * best * k, delta)
	_push(b, -way * best * (1.0 - k), delta)


static func _firm(w: Wildlife) -> float:
	if w.plan in ["sessile", "burrow"] or w.loc in ["sessile", "burrow", "climb"]:
		return 1e6
	if w.ridden:
		return 30.0
	return 5.0 if w.moving < 0.1 or w.tame == "stay" else 1.0


func _push(w: Wildlife, by: Vector3, delta: float) -> void:
	if by.length_squared() < 1e-10:
		return
	var p := w.position
	var r := p.length()
	var n := (p + by).normalized()
	if w.plan in ["walker", "hopper", "crawler", "tripod", "xeno"] and w.water_lift < 0.05 and w.swim_k < 0.3:
		if world.walk_blocked(n * r):
			return
		r += clampf(world.ground_point(n * r).length() - world.ground_point(p).length(), -0.2, 0.2)
	w.position = n * r
	# it has been walking against somebody for a while: it stops and thinks of something else
	if w.state == "move" and w.tame == "" and not w.ridden:
		if by.normalized().dot(w.heading) < -0.4:
			w.jam += delta
			if w.jam > 0.8:
				w.jam = 0.0
				w.state = "idle"
				w.timer = w.rng.randf_range(0.4, 2.0)
		else:
			w.jam = maxf(0.0, w.jam - delta)
