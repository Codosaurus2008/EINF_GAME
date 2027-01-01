class_name Commission
extends Control
## (Dec 25) The first start after an update: the graphics chip learns every surface of the game (see
## Programs), one per picture, on a page that is made for it - a board of lamps, one lights up after the
## other. It used to happen during the first landing, as a jerky wait. Space or the button: later.

const LAMPS := Vector2i(26, 8)

var next: Callable                   # what comes afterwards
var t := 0.0
var done := 0.0                      # 0 .. 1
var shown := 0.0
var count := 0
var what := "Starting the machines"
var skip := false
var over := false
var board: Control
var lit := 0
var worst := 0.0


static func wanted() -> bool:
	return Programs.needed() and (OS.get_cmdline_user_args().is_empty() or "commission=1" in OS.get_cmdline_user_args())


## (Dec 27) On all other days the programs lie on the disk and only have to be fetched. That happens unseen,
## one per picture, while you choose who plays and look at the map - with the rooms that come next (the cabin, the
## hall, the turntable, the battlefield), so that nothing has to be fetched when you get there.
static var helper: Commission = null
var quiet := false
var main: Node = null
var long := 0                        # so many pictures took long


static func warm_up(m: Node) -> void:
	if helper != null or Programs.needed() or not RenderingServer.get_current_rendering_driver_name().begins_with("opengl3") or not ResourceLoader.exists(Programs.STOCK):
		return
	helper = Commission.new()
	helper.quiet = true
	helper.main = m
	helper.visible = false
	helper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(helper)


## Is this a moment in which nothing moves?
func _calm(still := false) -> bool:
	if not quiet:
		return true
	var s: Variant = main.get("screen")
	if not is_instance_valid(s) or main.get("pod_open") != null:
		return false
	var sh: Variant = main.get("shutter")
	if is_instance_valid(sh) and (sh as Shutter).busy:
		return false
	if s is AccountScreen:
		return true
	var ms := s as MapScreen
	return ms != null and ms.ship_state == "map" and ms.t > 1.0 and (not still or ms.quiet > 0.8)


## The next picture (unseen: the next calm one)
func _next(still := false) -> void:
	await get_tree().process_frame
	if not is_inside_tree() or _calm(still):
		return
	# (you went on: the little rooms wait, and nothing in them is drawn or moves)
	var rooms := find_children("*", "SubViewport", true, false)
	for vp: SubViewport in rooms:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	process_mode = Node.PROCESS_MODE_DISABLED
	while is_inside_tree() and not _calm(still):
		await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_INHERIT
	for vp: Variant in rooms:
		if is_instance_valid(vp):
			(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _run_quiet() -> void:
	var t0 := Time.get_ticks_msec()
	await _next()
	for i in 3:
		Hangar.build_static(i)
		await _next()
	await _planets(0.0, 0.5)
	for step in 6:
		await _next(true)
		if not is_inside_tree():
			return
		match step:
			0: await _room("cabin", _cabin(), 0.0, 1.0)
			1: await _room("hall", _hall(), 0.0, 1.0)
			2: await _room("pod", _hatching(), 0.0, 1.0)
			3: await _room("table", _table(), 0.0, 1.0)
			4: await _field(clampi(Game.conquered + 1, 1, Game.PLANETS.size() - 1), 0.0, 1.0)
			5: await _room("cards", _cards(), 0.0, 1.0)
	if is_inside_tree():
		print("PROGRAMS fetched: %d in %.1f s, longest picture %.0f ms, %d long ones" % [count, (Time.get_ticks_msec() - t0) / 1000.0, worst, long])
		queue_free()


func _ready() -> void:
	if quiet:
		set_process(false)
		set_process_unhandled_key_input(false)
		_run_quiet()
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := Control.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	Retro.back(bg, func() -> Array: return [Retro.PANEL, 0, Color("#4a463d")])
	board = Control.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.draw.connect(_draw_board)
	add_child(board)
	var b := UI.button("Later", UI.GREY.lightened(0.4), Vector2(150, 40), 15)
	b.position = Vector2(1066, 640)
	b.tooltip_text = "The first landings take longer then"
	b.pressed.connect(func() -> void: skip = true)
	add_child(b)
	Retro.film(self)
	_run()


func _run() -> void:
	for i in 3:
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	if not Programs.nearly():
		await _planets(0.0, 0.62)
		for n in Game.PLANETS.size():
			if not skip and is_inside_tree():
				await _field(n, 0.62 + 0.18 * n / Game.PLANETS.size(), 0.62 + 0.18 * (n + 1) / Game.PLANETS.size())
		if not skip and is_inside_tree():
			await _room("The cabin of your capsule", _cabin(), 0.80, 0.88)
		if not skip and is_inside_tree():
			await _room("The hall of the crew", _hall(), 0.88, 0.91)
		if not skip and is_inside_tree():
			await _room("The hatching room", _hatching(), 0.91, 0.94)
		if not skip and is_inside_tree():
			await _room("The turntable", _table(), 0.94, 0.97)
	# (edition 6: the creatures live, no films any more)
	if Programs.nearly():
		# (edition 10: only the walls and the glass of the cabin are new)
		await _planets(0.0, 0.3, true)
		if not skip and is_inside_tree():
			await _room("The cabin of your capsule", _cabin(), 0.3, 1.0)
	elif not skip and is_inside_tree():
		await _room("The cards of the crew", _cards(), 0.97, 1.0)
	if not is_inside_tree():
		return
	print("COMMISSION %s: %d programs in %.1f s, longest picture %.0f ms" % ["left early" if skip else "done", count, (Time.get_ticks_msec() - t0) / 1000.0, worst])
	if not skip:
		Programs.finished()
		done = 1.0
		what = "Everything works. Almost everything."
		over = true
		Snd.ui("star", 0.7)
		await get_tree().create_timer(1.1).timeout
	if is_inside_tree():
		next.call()


## A picture: did it take long? (then only one new thing in the next one)
func _show(things: Array, a: float, b: float) -> void:
	var per := 1
	var i := 0
	while i < things.size() and not skip:
		var n := mini(per, things.size() - i)
		for q in range(i, i + n):
			(things[q] as Node3D).visible = true
		var t1 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var ms := (Time.get_ticks_usec() - t1) / 1000.0
		if not is_inside_tree():
			return
		worst = maxf(worst, ms)
		for q in range(i, i + n):
			(things[q] as Node3D).visible = false
		i += n
		count += n
		done = lerpf(a, b, float(i) / things.size())
		per = mini(per + 1, 6) if ms < 30.0 and not quiet else 1
		await _breath(ms)
		if not is_inside_tree():
			return


## After each picture (unseen on the map: a rest after a long one, so that the map stays smooth)
func _breath(ms: float) -> void:
	if not quiet:
		await get_tree().process_frame
		return
	if ms > 60.0:
		long += 1
		if main.get("screen") is MapScreen:
			for i in 14:
				await get_tree().process_frame
	await _next()


# ------------------------------------------------------------------ the surfaces of the planets
func _planets(a: float, b: float, only_news := false) -> void:
	var r := Programs.Room.new()
	if only_news:
		r.stock = Programs.news()
	add_child(r)
	var per := 1
	while not skip:
		var k := (maxf(r.at - r.shown.size(), 0.0) + r.shown.size() * r.light / 3.0) / maxi(r.stock.size(), 1)
		what = "Surface %d of %d, %s" % [mini(r.at + 1, r.stock.size()), r.stock.size(), ["in the sun", "by lamplight", "at night"][r.light]]
		done = lerpf(a, b, k)
		var t1 := Time.get_ticks_usec()
		var more := r.step(per)
		count += r.shown.size()
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		var ms := (Time.get_ticks_usec() - t1) / 1000.0
		worst = maxf(worst, ms)
		per = 1 if ms > 30.0 or quiet else mini(per + 1, 5)       # (what is on the disk already goes quickly)
		if not more:
			break
		await _breath(ms)
		if not is_inside_tree():
			return
	r.queue_free()


func _vp() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(96, 54)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X if Gfx.sharp() and not Gfx.plain else Viewport.MSAA_DISABLED     # (as on the planets)
	vp.scaling_3d_scale = 0.85
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	return vp


# ------------------------------------------------------------------ whole rooms, one piece after the other
func _room(title: String, vp: SubViewport, a: float, b: float, had := {}, far := false) -> void:
	what = title
	var things: Array = []
	for n: Node in vp.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var how := "many" if gi is MultiMeshInstance3D or gi is CPUParticles3D else ("text" if gi is Label3D else "one")
		var ms: Array = [gi.material_override] if gi.material_override != null else []
		var mesh: Mesh = (gi as MeshInstance3D).mesh if gi is MeshInstance3D else null
		if ms.is_empty() and mesh != null:
			for k in mesh.get_surface_count():
				var m := (gi as MeshInstance3D).get_surface_override_material(k)
				ms.append(m if m != null else mesh.surface_get_material(k))
		var fresh := false
		for m2: Variant in ms:
			if m2 != null:
				var k2 := Programs.key_of(how, m2)
				fresh = fresh or not had.has(k2)
				had[k2] = true
		gi.visible = false
		if fresh or gi is Label3D:
			gi.extra_cull_margin = 9000.0
			things.append(gi)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# (a picture in the full resolution goes to the screen another way than a slightly coarser one, and every
	# surface has its own program for each: both are learned)
	# (and one for the light of a lamp near by and one without: on the battlefield there are both)
	var lamps: Array = vp.find_children("*", "OmniLight3D", true, false).filter(func(l: Node) -> bool: return (l as OmniLight3D).visible) if far else []
	var ways: Array = [[0.85, true]]
	if not lamps.is_empty():
		ways.append([0.85, false])
	if not quiet:
		ways.append([1.0, true])
		if not lamps.is_empty():
			ways.append([1.0, false])
	for w in ways.size():
		if skip or not is_instance_valid(vp) or not is_inside_tree():
			break
		vp.scaling_3d_scale = float(ways[w][0])
		for l: Variant in lamps:
			if is_instance_valid(l):
				(l as OmniLight3D).visible = bool(ways[w][1])
		await _show(things, lerpf(a, b, float(w) / ways.size()), lerpf(a, b, float(w + 1) / ways.size()))
	if is_instance_valid(vp):
		ShaderStore.keep_all(vp)
		vp.queue_free()


var fields := {}                     # what has been seen on the battlefields before

## The battlefield of a planet, with one creature on it; every kind of thing once
func _field(n: int, a: float, b: float) -> void:
	var bs := BattleScreen.new()
	bs.planet_n = n
	bs._build_3d()
	bs.board3.flood(1.0)
	bs._next_arena()
	ArenaStage.samples(bs.stage)
	var vp := bs.vp
	bs.remove_child(vp)
	vp.size = Vector2i(96, 54)
	for tuner in vp.get_children():
		if tuner is VpTuner:
			vp.remove_child(tuner)
			tuner.free()
	add_child(vp)
	bs.cam3.look_at_from_position(Vector3(0, 15, 15), Vector3.ZERO)
	if n == 0:
		_crew(vp, true)
	for i in 2:
		await get_tree().process_frame       # (the shots of all elements are set up)
	if is_inside_tree():
		await _room("The battlefield of %s" % Game.PLANETS[n]["name"], vp, a, b, fields, true)
	bs.free()


func _hall() -> SubViewport:
	var vp := _vp()
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	ArmyScreen._air(vp)
	vp.add_child(Hangar.new())
	var cam := Camera3D.new()
	cam.position = Vector3(0, 4.35, 1.55)
	vp.add_child(cam)
	var pad := Hangar.pad(Color.WHITE, 0.74)
	pad.position.z = -6.0
	vp.add_child(pad)
	vp.add_child(ArmyScreen._blob())
	_crew(vp, false)
	return vp


## (Dec 27) The room where a pod is cracked: its spotlight shines nowhere else, so everything in it had to be
## learned at the very moment you opened a pod - three seconds of standstill
func _hatching() -> SubViewport:
	var hs := HatchScreen.new()
	hs.u = {"species": ["glacia"], "id": 7, "name": "", "lvl": 1, "strengths": [], "umbra": false}
	hs.visible = false
	add_child(hs)
	hs.pod.position.y = 0.0
	hs._glass_bits(Vector3(0, 1, 0), 1, 1.3)
	hs.steam.one_shot = false
	hs.steam.preprocess = 0.5
	hs.steam.emitting = true
	var vp := hs.vp
	for tuner in vp.get_children():
		if tuner is VpTuner:
			vp.remove_child(tuner)
			tuner.free()
	hs.remove_child(vp)
	vp.size = Vector2i(96, 54)
	add_child(vp)
	_crew(hs.hold, false)
	hs.queue_free()
	return vp


## One creature of every planet (and an Umbra) in the light of this place
func _crew(to: Node, line: bool) -> void:
	if quiet:
		# (only fetching: two that have everything between them - nine of them made the map jerk)
		for els: Array in [["pebble", "glacia", "mycelia", "ferrum"], ["aquora", "verdis", "voltara", "solara"]]:
			var uq := {"species": els, "id": 7, "lvl": 1, "strengths": [], "umbra": false}
			var mq := CreatureForge.build(els, 7, false, 1, CreatureSpecies.dna(uq), "ranged")
			to.add_child(mq)
			if line:
				Chimera.outline(mq, Color("#efe6c8"))
		return
	for p: String in CreatureSpecies.ALL:
		var u := {"species": [p], "id": 7, "lvl": 1, "strengths": [], "umbra": p == "pebble"}
		for role: String in ["ranged", "melee"]:
			if role == "melee" and p != "ferrum":
				continue
			var m := CreatureForge.build(u["species"], 7, u["umbra"], 1, CreatureSpecies.dna(u), role)
			to.add_child(m)
			if line:
				Chimera.outline(m, Color("#efe6c8"))


func _table() -> SubViewport:
	var st := CrewStage.studio(Vector2i(96, 80))
	add_child(st["vp"])
	_crew(st["turn"], false)
	return st["vp"]


## The little pictures on the cards
func _cards() -> SubViewport:
	var vp := CreatureSprites.stage(96, ["solara"])
	add_child(vp)
	_crew(vp, false)
	return vp


func _cabin() -> SubViewport:
	var vp := _vp()
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	var s := LoadingScreen.set_up(vp)
	(s["ck"] as Cockpit).process_mode = Node.PROCESS_MODE_DISABLED
	return vp


# ------------------------------------------------------------------ the page
func _process(delta: float) -> void:
	t += minf(delta, 0.05)
	shown = maxf(shown, done)
	board.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode in [KEY_SPACE, KEY_ENTER]:
		skip = true
		get_viewport().set_input_as_handled()


func _draw_board() -> void:
	var b := board
	var cream := Color(0.86, 0.79, 0.63)
	var ink := Color(0.075, 0.068, 0.060)
	# the red band with the title
	b.draw_rect(Rect2(0, 54, 1280, 132), Color(0.50, 0.135, 0.09))
	b.draw_rect(Rect2(0, 46, 1280, 4), cream)
	b.draw_rect(Rect2(0, 190, 1280, 4), cream)
	b.draw_string(UI.bold_font(), Vector2(68, 146), "ПУСКОНАЛАДКА", HORIZONTAL_ALIGNMENT_LEFT, -1, 84, cream)
	b.draw_string(UI.narrow_font(), Vector2(842, 112), "COMMISSIONING", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, cream)
	b.draw_string(UI.narrow_font(), Vector2(842, 146), "ONCE AFTER EVERY UPDATE", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(cream, 0.75))
	# the board of lamps
	var r := Rect2(64, 232, 1152, 330)
	b.draw_rect(r.grow(8), ink.lightened(0.10))
	b.draw_rect(r, ink)
	for c: Vector2 in [r.position + Vector2(-1, -1), Vector2(r.end.x + 1, r.position.y - 1), r.end + Vector2(1, 1), Vector2(r.position.x - 1, r.end.y + 1)]:
		b.draw_circle(c, 6.0, Color(0.62, 0.55, 0.42), true, -1.0, true)
		b.draw_line(c - Vector2(4, 3), c + Vector2(4, 3), ink, 1.6, true)
	var n := LAMPS.x * LAMPS.y
	var on := int(shown * n + 0.001)
	if on > lit:
		if lit / 3 != on / 3:
			Snd.ui("tab", 0.16, 0.9 + 0.3 * float(on) / n)
		lit = on
	for i in n:
		var p := r.position + Vector2(26.0 + (i % LAMPS.x) * 44.0, 26.0 + (i / LAMPS.x) * 39.8)
		var a := i < on
		var now := i == on and not over
		b.draw_circle(p, 13.0, Color(0.30, 0.27, 0.22), true, -1.0, true)
		b.draw_circle(p, 10.5, Color(0.09, 0.08, 0.07), true, -1.0, true)
		if a or now:
			var col := Color("#8fc46a") if over else (Color("#ffb04e") if a else Color("#ff6a3a"))
			var k := (0.86 + 0.14 * sin(t * 2.0 + i * 1.7)) if a else 0.5 + 0.5 * sin(t * 14.0)
			b.draw_circle(p, 19.0, Color(col, 0.13 * k), true, -1.0, true)
			b.draw_circle(p, 9.0, Color(col.r * k, col.g * k, col.b * k), true, -1.0, true)
			b.draw_circle(p + Vector2(-2.6, -2.8), 2.8, Color(1, 1, 0.9, 0.75 * k), true, -1.0, true)
		else:
			b.draw_circle(p, 9.0, Color(0.20, 0.14, 0.09), true, -1.0, true)
			b.draw_circle(p + Vector2(-2.6, -2.8), 2.2, Color(1, 1, 1, 0.13), true, -1.0, true)
	# the counter: enamel flaps
	var tx := "%03d" % int(round(shown * 100.0))
	for i in 3:
		var f := Rect2(64 + i * 50.0, 590, 46, 66)
		b.draw_rect(f, ink)
		b.draw_rect(Rect2(f.position, Vector2(46, 32)), ink.lightened(0.07))
		b.draw_string(UI.bold_font(), f.position + Vector2(0, 51), tx[i], HORIZONTAL_ALIGNMENT_CENTER, 46, 46, cream)
		b.draw_rect(Rect2(f.position + Vector2(0, 32), Vector2(46, 2)), Color(0, 0, 0, 0.8))
	b.draw_string(UI.bold_font(), Vector2(222, 648), "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, cream)
	b.draw_string(UI.head_font(), Vector2(290, 616), what, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, cream)
	b.draw_string(UI.font(), Vector2(290, 642), "Your graphics chip learns every surface of the game now, so that landings are quick", HORIZONTAL_ALIGNMENT_LEFT, 740, 16, Color(cream, 0.72))
	b.draw_string(UI.font(), Vector2(290, 665), "and smooth. This happens only once.", HORIZONTAL_ALIGNMENT_LEFT, 740, 16, Color(cream, 0.72))
