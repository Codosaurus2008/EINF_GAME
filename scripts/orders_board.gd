class_name OrdersBoard
extends Control
## (Dec 25) The board in the ship (and in your pocket on a planet, key J): the ration card, the day's
## three orders, the wanted animals of a planet and the long-term programme. What is finished is
## collected here - with a rubber stamp.

var pid := "pebble"
var closed: Callable
var photo: AnimalPhoto
var root: Control
var t := 0.0
var shard_l: Label
var scroll_y := 0
var _slam := {}                  # what was stamped just now -> when


static func open(parent: Node, planet_id: String, done: Callable = Callable()) -> OrdersBoard:
	var b := OrdersBoard.new()
	b.pid = planet_id
	b.closed = done
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(b)
	return b


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	Orders.new_day()
	photo = AnimalPhoto.new()
	add_child(photo)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := UI.panel(UI.GOLD)
	p.position = Vector2(36, 26)
	p.custom_minimum_size = Vector2(1208, 668)
	p.size = Vector2(1208, 668)
	add_child(p)
	root = Control.new()
	p.add_child(root)
	_build()


func _process(delta: float) -> void:
	t += delta
	if shard_l != null:
		shard_l.text = "%s shards" % Game.shards_text()


func close() -> void:
	if closed.is_valid():
		closed.call()
	queue_free()


func _at(c: Control, p: Vector2, s := Vector2.ZERO) -> Control:
	root.add_child(c)
	c.position = p
	if s != Vector2.ZERO:
		c.custom_minimum_size = s
		c.size = s
	return c


func _build() -> void:
	for c in root.get_children():
		c.queue_free()
	_at(UI.label("Orders", 28, UI.GOLD), Vector2(4, -4))
	_at(UI.caption("НАРЯДЫ  ·  ПАЁК  ·  ПРОГРАММА", UI.SOFT), Vector2(128, 12))
	shard_l = UI.label("", 18, UI.SHARD)
	shard_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_at(shard_l, Vector2(826, 3), Vector2(230, 26))
	var cb := UI.button("Close", UI.CYAN, Vector2(100, 38), 15)
	cb.pressed.connect(close)
	_at(cb, Vector2(1080, -4))
	_card()
	_today()
	_programme()
	_wanted()


## A paper sheet with free drawing on it
func _sheet(p: Vector2, s: Vector2, look: Callable, draw_it: Callable) -> Control:
	var c := PanelContainer.new()
	UI.paper(c, look, 0.0)
	_at(c, p, s)
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(over)
	over.draw.connect(draw_it.bind(over))
	return c


static func _txt(c: Control, p: Vector2, s: String, size: int, col: Color, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT, f: Font = null) -> void:
	c.draw_string(f if f != null else UI.font(), p, s, al, w, UI.fs(size), col)


## A rubber stamp in red ink; k 0 .. 1 = how far it has come down
static func stamp(c: Control, p: Vector2, big: String, small: String, k := 1.0, turn := -0.2, w := 118.0) -> void:
	if k <= 0.0:
		return
	var red := Color(0.62, 0.13, 0.09, 0.84 * minf(k, 1.0))
	c.draw_set_transform(p, turn, Vector2.ONE * lerpf(1.9, 1.0, minf(k, 1.0)))
	c.draw_rect(Rect2(-w * 0.5, -22, w, 44), red, false, 3.0)
	c.draw_rect(Rect2(-w * 0.5 + 5, -17, w - 10, 34), red, false, 1.2)
	c.draw_string(UI.bold_font(), Vector2(-w * 0.5, 2), big, HORIZONTAL_ALIGNMENT_CENTER, w, 18, red)
	c.draw_string(UI.narrow_font(), Vector2(-w * 0.5, 14), small, HORIZONTAL_ALIGNMENT_CENTER, w, 12, red)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _k(id: String) -> float:
	if not _slam.has(id):
		return 1.0
	return smoothstep(0.0, 0.14, t - float(_slam[id]))


func _collected(id: String, n: int, at: Vector2) -> void:
	if n <= 0:
		return
	_slam[id] = t
	Snd.ui("stamp")
	var l := UI.label("+%d shards" % n, 22, UI.SHARD)
	l.z_index = 5
	add_child(l)
	l.position = at
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", at.y - 60.0, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.1).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)
	_build()


# ------------------------------------------------------------------ the ration card
func _card() -> void:
	var ready := Orders.card_ready()
	var at := Orders.card_at()
	# (the card shows this week's stamps: a full one stays on the table until the next day)
	var done := at if ready or at > 0 else 7
	var c := _sheet(Vector2(0, 40), Vector2(764, 146), func() -> Array: return [2 if ready else 0, UI.INK_RED], func(o: Control) -> void:
		_txt(o, Vector2(18, 27), "RATION CARD", 17, UI.INK, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.bold_font())
		_txt(o, Vector2(170, 27), "ПАЁК КОСМОНАВТА", 13, UI.INK_SOFT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.narrow_font())
		_txt(o, Vector2(340, 27), "one box a day - a missed day costs nothing", 13, UI.INK_SOFT, 400.0, HORIZONTAL_ALIGNMENT_RIGHT)
		for i in 7:
			var r := Rect2(16 + i * 84.0, 40, 78, 90)
			var on := i < done
			o.draw_rect(r, Color(0.35, 0.25, 0.15, 0.07 if not (ready and i == at) else 0.20))
			o.draw_rect(r, Color(UI.INK_SOFT, 0.55), false, 1.2)
			_txt(o, r.position + Vector2(7, 19), str(i + 1), 13, UI.INK_SOFT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.bold_font())
			_txt(o, r.position + Vector2(0, 58), "%d" % Orders.day_pay(int(Orders.CARD_PAY[i])), 22 if i == 6 else 18, UI.INK_RED if i == 6 else UI.INK, 78.0, HORIZONTAL_ALIGNMENT_CENTER, UI.bold_font())
			_txt(o, r.position + Vector2(0, 78), "shards", 12, UI.INK_SOFT, 78.0, HORIZONTAL_ALIGNMENT_CENTER)
			if on:
				stamp(o, r.position + Vector2(39, 50), "GIVEN", "ВЫДАНО", _k("card") if i == done - 1 else 1.0, -0.35 + i * 0.07, 72.0))
	if ready:
		var b := UI.primary("Stamp", UI.GOLD, Vector2(130, 46), 17)
		b.pressed.connect(func() -> void: _collected("card", Orders.stamp_card(), Vector2(700, 130)))
		root.add_child(b)
		b.position = Vector2(618, 108)
	else:
		var l := UI.wrap_label("Next box tomorrow", 14, UI.INK_SOFT, 120)
		root.add_child(l)
		l.position = Vector2(618, 108)
	_anim(c, "card")


## keeps drawing a sheet while its stamp comes down
func _anim(c: Control, id: String) -> void:
	if _slam.has(id) and t - float(_slam[id]) < 0.3:
		var o := c.get_child(c.get_child_count() - 1) as Control
		var tw := o.create_tween()
		tw.tween_method(func(_f: float) -> void: o.queue_redraw(), 0.0, 1.0, 0.35)


# ------------------------------------------------------------------ the day's orders
func _today() -> void:
	var l: Array = Orders.st()["daily"]
	for i in mini(3, l.size()):
		var q: Dictionary = l[i]
		var done := bool(q["done"])
		var paid := bool(q["paid"])
		var id := "day%d" % i
		var p := Vector2(i * 258.0, 200)
		var lines := _wrap(str(q["text"]), 15, 212.0)
		var c := _sheet(p, Vector2(248, 168), func() -> Array: return [1 if done and not paid else 0, UI.INK_RED], func(o: Control) -> void:
			_txt(o, Vector2(16, 27), "ORDER No %d" % (absi(hash(str(Orders.st()["day"]) + str(i))) % 800 + 100), 13, UI.INK_SOFT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.mono_font())
			_txt(o, Vector2(130, 27), ["EASY", "NORMAL", "HARD"][i], 13, [UI.INK_GREEN, UI.INK_GOLD, UI.INK_RED][i], 102.0, HORIZONTAL_ALIGNMENT_RIGHT, UI.bold_font())
			o.draw_line(Vector2(16, 35), Vector2(232, 35), Color(UI.INK_SOFT, 0.5), 1.0)
			for k in lines.size():
				_txt(o, Vector2(16, 58 + k * 20.0), lines[k], 15, UI.INK)
			var r := Rect2(16, 116, 216, 9)
			o.draw_rect(r, Color(0.35, 0.25, 0.15, 0.16))
			o.draw_rect(Rect2(r.position, Vector2(r.size.x * float(q["have"]) / float(q["goal"]), 9)), UI.INK_GREEN if done else UI.INK_GOLD)
			_txt(o, Vector2(16, 149), "%d / %d" % [q["have"], q["goal"]], 14, UI.INK_SOFT)
			if not done or paid:
				_txt(o, Vector2(100, 149), "%d shards" % int(q["pay"]), 16, UI.INK, 132.0, HORIZONTAL_ALIGNMENT_RIGHT, UI.bold_font())
			if paid:
				stamp(o, Vector2(128, 84), "DONE", "ВЫПОЛНЕНО", _k(id), -0.16, 150.0))
		if done and not paid:
			var b := UI.primary("Collect  ·  %d" % int(q["pay"]), UI.GOLD, Vector2(140, 38), 15)
			b.pressed.connect(func() -> void: _collected(id, Orders.collect_daily(i), p + Vector2(140, 170)))
			root.add_child(b)
			b.position = p + Vector2(96, 116)
		_anim(c, id)


static func _wrap(s: String, size: int, w: float) -> Array:
	var out: Array = []
	var line := ""
	for word: String in s.split(" "):
		var tryit := (line + " " + word).strip_edges()
		if UI.font().get_string_size(tryit, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(size)).x > w and line != "":
			out.append(line)
			line = word
		else:
			line = tryit
	out.append(line)
	return out


# ------------------------------------------------------------------ first steps and the programme
func _programme() -> void:
	var y := 384.0
	_at(UI.caption("The programme  ·  ПРОГРАММА", UI.GOLD), Vector2(2, y))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_at(sc, Vector2(0, y + 22), Vector2(764, 232))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	sc.add_child(vb)
	var s := Orders.start_step()
	if s < Orders.START.size():
		var g: Array = Orders.START[s]
		var goal := int(g[2])
		var have := mini(Orders.count(str(g[1])), goal)
		vb.add_child(_line("First steps  %d / %d" % [s + 1, Orders.START.size()], str(g[0]), have, goal, int(g[3]), true,
			func() -> void: _collected("start", Orders.collect_start(), Vector2(650, 430))))
	var rows: Array = []
	for k in Orders.PROGRAMME.size():
		var p: Array = Orders.PROGRAMME[k]
		var steps: Array = p[2]
		var i := Orders.step_of(str(p[1]))
		var h := Orders.count(str(p[1]))
		if i >= steps.size():
			rows.append([3.0, k, i, h])
		else:
			rows.append([0.0 if h >= int(steps[i]) else 2.0 - float(h) / float(steps[i]), k, i, h])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for r: Array in rows:
		var p2: Array = Orders.PROGRAMME[r[1]]
		var st2: Array = p2[2]
		var i2 := int(r[2])
		var over := i2 >= st2.size()
		var goal2 := int(st2[mini(i2, st2.size() - 1)])
		vb.add_child(_line("%s  %d / %d" % [p2[0], mini(i2 + 1, st2.size()), st2.size()], Orders.say(str(p2[3]), goal2), mini(int(r[3]), goal2), goal2,
			0 if over else int(Orders.STEP_PAY[i2]), false, func() -> void: _collected("prog", Orders.collect_step(int(r[1])), Vector2(650, 470))))
	sc.scroll_vertical = scroll_y


func _line(title: String, what: String, have: int, goal: int, pay: int, first: bool, take: Callable) -> Control:
	var done := have >= goal and pay > 0
	var row := PanelContainer.new()
	var sb := UI.card(done or first, UI.GOLD)
	sb.set_content_margin_all(7)
	sb.content_margin_left = 14
	row.add_theme_stylebox_override("panel", sb)
	row.custom_minimum_size = Vector2(750, 46)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	row.add_child(hb)
	var a := UI.label(title, 14, UI.GOLD if first or done else UI.SOFT)
	a.custom_minimum_size = Vector2(170, 0)
	hb.add_child(a)
	var w := UI.label(what, 15, UI.TEXT)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.clip_text = true
	w.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	w.tooltip_text = what
	w.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_child(w)
	if done:
		var b := UI.primary("Collect  ·  %d" % pay, UI.GOLD, Vector2(140, 34), 14)
		b.pressed.connect(func() -> void:
			var sc := row.get_parent().get_parent() as ScrollContainer
			scroll_y = sc.scroll_vertical if sc != null else 0
			take.call())
		hb.add_child(b)
	else:
		var n := UI.label("done" if pay == 0 else "%d / %d" % [have, goal], 14, UI.GREEN if pay == 0 else UI.SOFT)
		hb.add_child(n)
		if pay > 0:
			hb.add_child(UI.label("%d shards" % pay, 14, UI.SHARD))
	return row


# ------------------------------------------------------------------ wanted animals
func _wanted() -> void:
	var x := 784.0
	var n := Game.planet_index(pid)
	var last := mini(Game.conquered, Game.SUN - 1)
	n = clampi(n, 0, last)
	pid = str(Game.planet(n)["id"])
	_at(UI.label("Wanted on %s" % Game.planet(n)["name"], 19, UI.TEXT), Vector2(x + 2, 42))
	_at(UI.caption("РАЗЫСКИВАЮТСЯ", UI.SOFT), Vector2(x + 2, 68))
	for d: int in [-1, 1]:
		var b := UI.button("‹" if d < 0 else "›", UI.CYAN, Vector2(40, 36), 20)
		b.disabled = n + d < 0 or n + d > last
		b.pressed.connect(func() -> void:
			pid = str(Game.planet(n + d)["id"])
			_build())
		_at(b, Vector2(x + 308 + (44 if d > 0 else 0), 44))
	var l := Orders.wanted_on(pid)
	for i in l.size():
		var id := str(l[i])
		var state := Orders.wanted_state(id)
		var known := Game.species_found(pid, id) or state > 0
		var p := Vector2(x, 90 + i * 112.0)
		var pay := Orders.wanted_pay(pid, id)
		var c := _sheet(p, Vector2(396, 106), func() -> Array: return [1 if state == 1 else 0, UI.INK_RED], func(o: Control) -> void:
			o.draw_rect(Rect2(10, 10, 118, 86), Color(0.30, 0.24, 0.16, 0.12))
			o.draw_rect(Rect2(10, 10, 118, 86), Color(UI.INK_SOFT, 0.5), false, 1.0)
			_txt(o, Vector2(140, 30), str(AnimalTraits.of(id)["name"]), 17, UI.INK, 246.0, HORIZONTAL_ALIGNMENT_LEFT, UI.bold_font())
			var tp := Nature.temper(id, Biomes.species(id))
			var need := Nature.orbs_needed(id)
			_txt(o, Vector2(140, 51), "%s  ·  %s" % [str(Nature.TEMPER_NAME[tp]).get_slice(" -", 0), "one orb" if need == 1 else "%d orbs in a row" % need], 13, UI.INK_RED if tp == "danger" else UI.INK_SOFT)
			_txt(o, Vector2(140, 69), "Fusion: +%d %%" % int(round(AnimalTraits.fusibility(id) * 100.0)), 13, UI.INK_GREEN)
			if state != 1:
				_txt(o, Vector2(140, 91), "%d shards" % pay, 16, UI.INK, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.bold_font())
			if state == 2:
				stamp(o, Vector2(326, 72), "CAUGHT", "ПОЙМАН", _k(id), -0.2, 104.0))
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_at(pic, p + Vector2(11, 11), Vector2(116, 84))
		photo.into(pic, id)
		if not known:
			pic.self_modulate = Color(0.16, 0.13, 0.10, 0.85)      # (never seen: only its shape)
		if state == 1:
			var b2 := UI.primary("Collect  ·  %d" % pay, UI.GOLD, Vector2(140, 34), 14)
			b2.pressed.connect(func() -> void: _collected(id, Orders.collect_wanted(pid, id), p + Vector2(180, 100)))
			root.add_child(b2)
			b2.position = p + Vector2(240, 54)
		_anim(c, id)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode in [KEY_J, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		close()
