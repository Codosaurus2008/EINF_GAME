class_name BuildSite
extends Interactable
## A place where the player can construct something (first draft: the Gem Mine).
## The site number is the save key in Game.planet_dev[planet]["buildings"].

var pid := ""
var index := 0
var accent := Color.CYAN
var look: Node3D
var ring: Node3D = null
var wheel: Node3D = null
var t := 0.0
var full := false              # a full mine stops (the wheel stands still) until you collect


func setup(planet_id: String, i: int, planet_accent: Color) -> void:
	pid = planet_id
	index = i
	accent = planet_accent
	key = "site:%d" % i
	reach = 5.5
	add_hitbox(1.8, Vector3(0, 1.2, 0))
	refresh()


func building() -> Dictionary:
	return Game.building_at(pid, index)


func prompt() -> String:
	var b := building()
	if b.is_empty():
		return "Inspect building site"
	if bool(b.get("damaged", false)):
		return "Shard Mine (wrecked)"
	return "Shard Mine (full!)" if full else "Shard Mine" 


func interact(screen: Node) -> void:
	screen.call("open_site", self)


func refresh() -> void:
	if look:
		look.queue_free()
	look = Node3D.new()
	add_child(look)
	ring = null
	wheel = null
	var b := building()
	title = "Building site %d" % (index + 1) if b.is_empty() else str(PlanetDev.BUILDINGS[b["type"]]["name"])
	# (Dec 24) the foundation: a six-sided steel plate, striped edge, bolts - for the free place too
	var k := Suit.Kit.new()
	k.add(Suit.turned([Vector2(0.001, 0.26), Vector2(2.12, 0.26), Vector2(2.20, 0.22), Vector2(2.38, -0.15), Vector2(2.38, -0.20)], 6), Color("#a7a497"), Suit.SHELL)
	for i in 6:
		var g := TAU * i / 6.0
		var c0 := Vector3(cos(g), 0, sin(g)) * 2.16
		var c1 := Vector3(cos(g + TAU / 6.0), 0, sin(g + TAU / 6.0)) * 2.16
		for q in 8:
			var m := c0.lerp(c1, (q + 0.5) / 8.0) + Vector3(0, 0.255, 0)
			k.add(Suit.rbox(Vector3(0.125, 0.018, 0.075), 0.012, 1), Color("#c2952f") if q % 2 == 0 else Color("#2a2724"), Suit.SHELL, Transform3D(Basis(Vector3.UP, -g - PI / 6.0 - PI * 0.5), m))
		k.add(Suit.turned([Vector2(0.001, 0.05), Vector2(0.06, 0.045), Vector2(0.075, 0.0)], 6), Suit.GREY, Suit.METAL, Suit.at(c0 * 0.86 + Vector3(0, 0.26, 0)))
	if b.is_empty():
		# the surveyor's pole: red and white, a lamp on top, a ring of light that turns
		for i in 8:
			k.add(Suit.turned([Vector2(0.05, 0.25), Vector2(0.052, 0.24), Vector2(0.052, 0.01), Vector2(0.05, 0.0)], 12), Retro.RED if i % 2 == 0 else Retro.ENAMEL, Suit.SHELL, Suit.at(Vector3(1.6, 0.24 + i * 0.25, 0)))
		k.add(Suit.ball(0.10, 14, 10), Color("#d98a3a"), Suit.GLOW, Suit.at(Vector3(1.6, 2.32, 0)))
		for i in 3:
			k.add(Suit.hose([Vector3(1.6, 0.9, 0), Vector3(1.6, 0.25, 0) + Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 0.42], 0.018, 6), Suit.GREY, Suit.METAL)
		ring = Node3D.new()
		ring.position = Vector3(0, 1.3, 0)
		look.add_child(ring)
		var holo := ExploreShaders.material("holo", {"color": Color(1.0, 0.62, 0.25, 0.50), "fade_top": 0.0})
		WorldProps.part(ring, WorldProps.torus(1.1, 1.18, 6), holo, Vector3.ZERO)
		WorldProps.part(ring, WorldProps.torus(0.7, 0.75, 6), holo, Vector3(0, 0.25, 0))
		WorldProps.part(look, WorldProps.cyl(0.35, 0.35, 30.0, 12), ExploreShaders.material("holo", {"color": Color(1.0, 0.62, 0.25, 0.16), "stripes": 8.0}), Vector3(0, 15.3, 0))
	else:
		_build_mine(k)
		if bool(b.get("damaged", false)):
			# wrecked: the headframe leans over, the wheel stands still, a red warning light
			look.rotation = Vector3(0.12, 0, 0.3)
			wheel = null
			var warn := OmniLight3D.new()
			warn.light_color = Color(1.0, 0.15, 0.1)
			warn.light_energy = 2.0
			warn.omni_range = 7.0
			warn.position = Vector3(0, 3.0, 0)
			look.add_child(warn)
	look.add_child(kit_node(k, 2.0))
	WorldProps.solid_cyl(look, 2.3, 0.5, Vector3(0, 0.1, 0))


static func kit_node(k: Suit.Kit, ws := 1.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = k.mesh()
	var m := Suit.make_mat()
	m.set_shader_parameter("wsize", ws)
	n.material_override = m
	return n


## Shard mine: an orange drilling tower with a winch wheel, a control box with instruments, a
## steel bin for what comes up. (Different planets can get their own look later: check pid here.)
func _build_mine(k: Suit.Kit) -> void:
	var crystal := Color("#cfe6da").lerp(accent, 0.45)
	var O := Retro.ORANGE
	var E := Retro.ENAMEL
	var G := Suit.GREY
	# the shaft: a dark hole in a striped collar
	k.add(Suit.turned([Vector2(0.001, 0.30), Vector2(0.60, 0.30)], 30), Color("#0d0c0b"), Suit.RUBBER)
	k.add(Suit.turned([Vector2(0.60, 0.30), Vector2(0.62, 0.46), Vector2(0.70, 0.48), Vector2(0.80, 0.44), Vector2(0.84, 0.26)], 30), E, Suit.SHELL)
	for i in 10:
		var g := TAU * i / 10.0
		k.add(Suit.rbox(Vector3(0.10, 0.05, 0.02), 0.012, 1), Color("#2a2724"), Suit.SHELL, Transform3D(Basis(Vector3.UP, -g + PI * 0.5), Vector3(cos(g) * 0.825, 0.38, sin(g) * 0.825)))
	# four legs that lean together, braces between them
	var legs: Array = []
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			legs.append([Vector3(sx * 1.05, 0.24, sz * 0.85), Vector3(sx * 0.30, 4.05, sz * 0.24)])
	for l: Array in legs:
		k.add(Suit.hose([l[0], l[1]], 0.075, 4), O, Suit.SHELL)
		k.add(Suit.rbox(Vector3(0.17, 0.05, 0.17), 0.03, 2), Color("#4c4e4d"), Suit.SHELL, Suit.at(l[0]))
	for pair: Array in [[0, 1], [2, 3], [0, 2], [1, 3]]:
		var a: Array = legs[pair[0]]
		var c: Array = legs[pair[1]]
		for i in 4:
			var t0 := 0.12 + i * 0.22
			var t1 := t0 + 0.22
			var p0 := (a[0] as Vector3).lerp(a[1], t0)
			var p1 := (c[0] as Vector3).lerp(c[1], t1)
			var p2 := (c[0] as Vector3).lerp(c[1], t0)
			var p3 := (a[0] as Vector3).lerp(a[1], t1)
			k.add(Suit.hose([p0, p1] if i % 2 == 0 else [p2, p3], 0.026, 6), G, Suit.SHELL)
			k.add(Suit.hose([p3, p1], 0.030, 6), O, Suit.SHELL)
	# the head: a platform, the bearings of the wheel, a floodlight
	k.add(Suit.rbox(Vector3(0.46, 0.05, 0.42), 0.03, 2), Color("#4c4e4d"), Suit.SHELL, Suit.at(Vector3(0, 4.06, 0)))
	for sx: float in [-1.0, 1.0]:
		k.add(Suit.rbox(Vector3(0.05, 0.22, 0.12), 0.03, 2), E, Suit.SHELL, Suit.at(Vector3(sx * 0.20, 4.26, 0)))
		k.add(Suit.turned([Vector2(0.001, 0.05), Vector2(0.07, 0.045), Vector2(0.08, 0.0)], 14), Retro.BRASS, Suit.METAL, Suit.at(Vector3(sx * 0.25, 4.32, 0), Vector3(0, 0, -sx * PI * 0.5)))
	k.add(Suit.turned([Vector2(0.03, 0.12), Vector2(0.08, 0.08), Vector2(0.17, -0.06), Vector2(0.18, -0.09), Vector2(0.15, -0.08)], 20), Retro.RED, Suit.SHELL, Suit.at(Vector3(0.52, 3.55, 0.42), Vector3(0.9, 0, 0.3)))
	k.add(Suit.ball(0.10, 12, 8), Color("#e0b878"), Suit.GLOW, Suit.at(Vector3(0.545, 3.48, 0.48), Vector3(0.9, 0, 0.3), Vector3(1, 0.5, 1)))
	# the drill pipe with its clamps, the rope
	k.add(Suit.hose([Vector3(0, 3.95, 0), Vector3(0, 0.30, 0)], 0.055, 12), G, Suit.METAL)
	for i in 4:
		k.add(Suit.turned([Vector2(0.06, 0.07), Vector2(0.095, 0.05), Vector2(0.095, -0.05), Vector2(0.06, -0.07)], 14), Retro.BRASS, Suit.METAL, Suit.at(Vector3(0, 0.9 + i * 0.85, 0)))
	k.add(Suit.hose([Vector3(0, 4.32, 0.62), Vector3(0, 0.34, 0.40)], 0.012, 5), Color("#3a3835"), Suit.RUBBER)
	# the control box: instruments, lamps, a lever, its sign
	var bx := Suit.at(Vector3(-1.40, 0.26, 0.80), Vector3(0, -0.5, 0))
	k.add(Suit.rbox(Vector3(0.36, 0.50, 0.24), 0.05, 3), E, Suit.SHELL, bx * Suit.at(Vector3(0, 0.55, 0)))
	k.add(Suit.rbox(Vector3(0.37, 0.06, 0.25), 0.03, 2), Retro.RED, Suit.SHELL, bx * Suit.at(Vector3(0, 0.12, 0)))
	k.add(Suit.rbox(Vector3(0.30, 0.20, 0.02), 0.012, 1), Color("#37332d"), Suit.SHELL, bx * Suit.at(Vector3(0, 0.76, 0.238)))
	for i in 2:
		var gt := bx * Suit.at(Vector3(-0.14 + i * 0.28, 0.78, 0.262), Vector3(PI * 0.5, 0, 0))
		k.add(Suit.turned([Vector2(0.001, 0.0), Vector2(0.085, 0.0)], 22), Color("#d9d0b8"), Suit.RUBBER, gt)
		k.add(Suit.turned([Vector2(0.083, 0.0), Vector2(0.088, 0.016), Vector2(0.105, 0.016), Vector2(0.11, 0.0)], 22), G, Suit.METAL, gt)
		k.add(Suit.rbox(Vector3(0.004, 0.003, 0.034), 0.002, 1), Retro.RED, Suit.SHELL, gt * Suit.at(Vector3(0.012, 0.006, -0.02), Vector3(0, -0.7 + i * 1.3, 0)))
	for i in 3:
		k.add(Suit.turned([Vector2(0.001, 0.035), Vector2(0.028, 0.028), Vector2(0.034, 0.0)], 12), [Color("#64884e"), Color("#c2923a"), Color("#b03a2c")][i], Suit.PLASTIC, bx * Suit.at(Vector3(-0.16 + i * 0.16, 0.47, 0.24), Vector3(PI * 0.5, 0, 0)))
	k.add(Suit.hose([bx * Vector3(0.36, 0.60, 0.05), bx * Vector3(0.46, 0.64, 0.05), bx * Vector3(0.50, 0.86, 0.05)], 0.018, 8), G, Suit.METAL)
	k.add(Suit.ball(0.045, 12, 8), Retro.RED, Suit.SHELL, Suit.at(bx * Vector3(0.505, 0.90, 0.05)))
	k.add(Suit.turned([Vector2(0.001, 0.13), Vector2(0.06, 0.11), Vector2(0.085, 0.05), Vector2(0.09, 0.0)], 16), Color("#d98a3a"), Suit.GLOW, bx * Suit.at(Vector3(0, 1.05, 0)))
	# hoses to the shaft, the steel bin for the shards
	for i in 3:
		k.add(Suit.hose([bx * Vector3(0.36, 0.20 + i * 0.09, -0.10), Vector3(-0.98, 0.42 + i * 0.05, 0.42 - i * 0.06), Vector3(-0.76, 0.46, 0.20 - i * 0.12)], 0.030 - i * 0.006, 8), [Color("#37322d"), Retro.RED, Color("#a7a497")][i], Suit.RUBBER)
	for e: Array in [[Vector3(0, 0.26, 0.40), Vector3(0.44, 0.22, 0.035)], [Vector3(0, 0.26, -0.40), Vector3(0.44, 0.22, 0.035)], [Vector3(0.42, 0.26, 0), Vector3(0.035, 0.22, 0.42)], [Vector3(-0.42, 0.26, 0), Vector3(0.035, 0.22, 0.42)], [Vector3(0, 0.06, 0), Vector3(0.42, 0.03, 0.40)]]:
		k.add(Suit.rbox(e[1], 0.02, 2), Retro.SLATE, Suit.SHELL, Suit.at(Vector3(1.64, 0.24, 0.98) + (e[0] as Vector3)))
	k.add(Suit.hose([Vector3(1.22, 0.74, 0.58), Vector3(2.06, 0.74, 0.58), Vector3(2.06, 0.74, 1.38), Vector3(1.22, 0.74, 1.38)], 0.026, 8, 1.0, true), O, Suit.SHELL)
	# the winch wheel
	wheel = Node3D.new()
	wheel.position = Vector3(0, 4.32, 0)
	look.add_child(wheel)
	var wk := Suit.Kit.new()
	var rim := []
	for i in 32:
		var g := TAU * i / 32.0
		rim.append(Vector3(0, cos(g) * 0.62, sin(g) * 0.62))
	for x: float in [-0.045, 0.045]:
		var r2 := []
		for p: Vector3 in rim:
			r2.append(p + Vector3(x, 0, 0))
		wk.add(Suit.hose(r2, 0.030, 8, 1.0, true), Retro.RED, Suit.SHELL)
	for i in 6:
		var g := TAU * i / 6.0
		wk.add(Suit.hose([Vector3.ZERO, Vector3(0, cos(g) * 0.60, sin(g) * 0.60)], 0.028, 6), Retro.RED, Suit.SHELL)
	wk.add(Suit.turned([Vector2(0.001, 0.12), Vector2(0.09, 0.11), Vector2(0.11, 0.06), Vector2(0.11, -0.06), Vector2(0.09, -0.11), Vector2(0.001, -0.12)], 18), Retro.BRASS, Suit.METAL, Suit.at(Vector3.ZERO, Vector3(0, 0, PI * 0.5)))
	wheel.add_child(kit_node(wk, 1.6))
	# what it brought up so far
	var gem := ExploreShaders.nature(crystal, crystal, 1.2, 0.0, 0.5, 0.1, 0.3)
	for i in 7:
		var a := i * 0.9
		WorldProps.part(look, WorldProps.cyl(0.0, 0.10 + (i % 3) * 0.03, 0.42 + (i % 2) * 0.16, 6), gem, Vector3(1.64 + cos(a) * 0.22, 0.52, 0.98 + sin(a) * 0.22), Vector3(0.45 * cos(a), a, 0.45 * sin(a)))
	var lb := Label3D.new()
	lb.text = "ШАХТА %d" % (index + 1)
	lb.font = UI.bold_font()
	lb.font_size = 48
	lb.pixel_size = 0.0016
	lb.modulate = Color("#8f2f24")
	lb.outline_size = 0
	lb.shaded = true
	lb.double_sided = false
	lb.visibility_range_end = 25.0
	lb.transform = bx * Suit.at(Vector3(0, 0.28, 0.244))
	look.add_child(lb)
	# solid: you bump into the headframe, the boiler and the crystal heap (no walking through)
	WorldProps.solid_box(look, Vector3(2.2, 4.6, 1.6), Vector3(0, 2.3, -0.3))
	WorldProps.solid_cyl(look, 0.45, 1.2, Vector3(-1.4, 0.6, 0.8))
	WorldProps.solid_cyl(look, 0.55, 0.8, Vector3(1.64, 0.4, 0.98))
	var l := OmniLight3D.new()
	l.light_color = Color("#ffcf8a")
	l.omni_range = 5.0
	l.light_energy = 1.0
	l.position = Vector3(0.6, 3.2, 0.7)
	look.add_child(l)


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("build_site", _pt)


func _update_frame(delta: float) -> void:
	t += delta
	if ring:
		ring.rotation.y += delta * 0.8
		ring.position.y = 1.3 + sin(t * 1.5) * 0.12
	if wheel and int(t * 2.0) != int((t - delta) * 2.0):
		full = Game.mine_stock(pid) >= Game.mine_cap(Game.planet_index(pid))
	if wheel and not full:
		wheel.rotation.x += delta * 1.5
