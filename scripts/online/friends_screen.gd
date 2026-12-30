class_name FriendsScreen
extends Control
## (Dec 30) THE RADIO ROOM: your call sign and code, the torches on your ship, the team you leave behind
## and your friends - light a torch, fight their team, send one of six messages. What it shows comes from
## Radio (which also remembers it when there is no connection).

const W := 1176.0
const LEFT := 372.0
const LX := 396.0

var main
var root: Control
var left: Control
var list: VBoxContainer
var scroll: ScrollContainer
var note: Label
var code_edit: LineEdit
var lamp: Control
var lamp_l: Label
var t := 0.0
var menu: Control = null
var _sure := ""                     # what the next click really does (removing a friend, leaving)
var _joined_view := false


static func open(parent: Control, m: Node) -> FriendsScreen:
	for c: Node in parent.get_children():
		if c is FriendsScreen:
			return c
	var s := FriendsScreen.new()
	s.main = m
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(s)
	return s


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := UI.panel(UI.ORANGE)
	p.position = Vector2(36, 26)
	p.custom_minimum_size = Vector2(1208, 668)
	p.size = Vector2(1208, 668)
	add_child(p)
	root = Control.new()
	p.add_child(root)
	_build()
	if Radio.me != null:
		Radio.me.updated.connect(_fill)
		Radio.me.watched = true
		if Radio.joined():
			Radio.me.sync()


func _exit_tree() -> void:
	if Radio.me != null:
		Radio.me.watched = false


func close() -> void:
	queue_free()


func _at(c: Control, p: Vector2, s := Vector2.ZERO, on: Control = null) -> Control:
	(on if on != null else root).add_child(c)
	c.position = p
	if s != Vector2.ZERO:
		c.custom_minimum_size = s
		c.size = s
	return c


func _process(delta: float) -> void:
	t += delta
	if lamp != null:
		lamp.queue_redraw()


func _build() -> void:
	for c in root.get_children():
		root.remove_child(c)
		c.queue_free()
	_joined_view = Radio.joined()
	_at(UI.label("Friends", 28, UI.GOLD), Vector2(4, -4))
	_at(UI.caption("РАДИОРУБКА  ·  ФАКЕЛЫ  ·  ТОВАРИЩЕСКИЕ БОИ", UI.SOFT), Vector2(136, 12))
	lamp = Control.new()
	lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(lamp, Vector2(706, 0), Vector2(30, 30))
	lamp.draw.connect(func() -> void:
		var c := _state_color()
		var k := 0.75 + 0.25 * sin(t * (6.0 if _state() == "calling" else 1.5))
		for i in 4:
			lamp.draw_circle(Vector2(15, 15), 15.0 - i * 3.0, Color(c, 0.10 * k))
		lamp.draw_circle(Vector2(15, 15), 6.0, c.darkened(0.25 - 0.25 * k), true, -1.0, true)
		lamp.draw_arc(Vector2(15, 15), 7.5, 0, TAU, 32, Retro.IRON, 2.0, true))
	lamp_l = UI.label("", 14, UI.SOFT)
	_at(lamp_l, Vector2(740, 4), Vector2(330, 24))
	var cb := UI.button("Close", UI.CYAN, Vector2(100, 38), 15)
	cb.pressed.connect(close)
	_at(cb, Vector2(1076, -4))
	if not _joined_view:
		_first_time()
	else:
		left = Control.new()
		_at(left, Vector2(0, 44), Vector2(LEFT, 590))
		_add_row()
		scroll = ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_at(scroll, Vector2(LX, 100), Vector2(W - LX, 534))
		list = VBoxContainer.new()
		list.add_theme_constant_override("separation", 8)
		list.custom_minimum_size = Vector2(W - LX - 14.0, 0)
		scroll.add_child(list)
	_fill()


func _state() -> String:
	return Radio.me.state if Radio.me != null else "lost"


func _state_color() -> Color:
	return {"on": Color("#9fd07a"), "calling": UI.GOLD, "silent": UI.GREY.lightened(0.2), "lost": UI.RED, "off": UI.GREY.lightened(0.2)}[_state()]


## Everything that can change: called for every answer of the server
func _fill() -> void:
	if not is_inside_tree():
		return
	if Radio.joined() != _joined_view:
		_build()
		return
	lamp_l.text = {"on": "On the air", "calling": "Calling...", "silent": "The radio station is not on the air yet",
		"lost": "No connection - the rest of the game goes on", "off": "Not on the air"}[_state()]
	if not _joined_view:
		return
	for c in left.get_children():
		left.remove_child(c)
		c.queue_free()
	_card()
	_torches()
	_team()
	var y := scroll.scroll_vertical
	for c2 in list.get_children():
		list.remove_child(c2)
		c2.queue_free()
	for f: Dictionary in Radio.st()["asks"]:
		list.add_child(_ask_row(f))
	for f2: Dictionary in Radio.friends():
		list.add_child(_friend_row(f2))
	for f3: Dictionary in Radio.st()["asked"]:
		list.add_child(_asked_row(f3))
	if list.get_child_count() == 0:
		_nobody()
	list.add_child(_leave_row())
	scroll.set_deferred("scroll_vertical", y)


# ------------------------------------------------------------------ the first time
func _first_time() -> void:
	var c := PanelContainer.new()
	UI.paper(c, func() -> Array: return [0, UI.INK_RED], 28.0)
	_at(c, Vector2(218, 70), Vector2(740, 0))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	c.add_child(vb)
	var h := UI.label("Choose your call sign", 28, UI.INK)
	vb.add_child(h)
	vb.add_child(UI.wrap_label("With it you get a code. Friends who have your code can light a torch on your ship: every torch makes your fusions and hybrids 3 % more likely for a day. And you can fight against the teams of your friends, even while they sleep.", 17, UI.INK, 680))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var ed := _edit("Call sign", 16, 330.0)
	ed.text = str(Game.current_user().get("name", "")).left(16)
	row.add_child(ed)
	var b := UI.primary("Go on the air", UI.GOLD, Vector2(200, 48), 18)
	row.add_child(b)
	note = UI.wrap_label("", 15, UI.INK_RED, 680)
	vb.add_child(note)
	vb.add_child(UI.wrap_label("What the radio station gets: your call sign, how many planets you have freed, how many creatures you have, your strongest creature and the team you leave for your friends. No real name, no e-mail, no password, and nobody can write to you freely. You can delete it all again on this page.", 14, UI.INK_SOFT, 680))
	var go := func() -> void:
		if b.disabled:
			return
		b.disabled = true
		note.text = "Calling..."
		Radio.me.join(ed.text, func(d: Dictionary) -> void:
			if not is_instance_valid(b):
				return
			b.disabled = false
			note.text = ""
			if d.has("error"):
				note.text = str(d["text"]) if str(d["error"]) != "silent" else "The radio station is not on the air yet. Try again later - you need a connection to the internet for this."
			else:
				Snd.ui("scan_done", 0.8)
				_build())
	b.pressed.connect(go)
	ed.text_submitted.connect(func(_s: String) -> void: go.call())


func _edit(hint: String, n: int, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.max_length = n
	e.custom_minimum_size = Vector2(w, 44)
	e.add_theme_font_size_override("font_size", UI.fs(17))
	e.add_theme_stylebox_override("normal", UI.style(Color(0.105, 0.098, 0.088, 0.95), UI.LINE, 6, 1))
	e.add_theme_stylebox_override("focus", UI.style(Color(0.150, 0.140, 0.126, 0.97), Color(UI.GOLD, 0.8), 6, 1))
	return e


# ------------------------------------------------------------------ left: you
func _card() -> void:
	var c := PanelContainer.new()
	UI.paper(c, func() -> Array: return [0, UI.INK_RED], 0.0)
	_at(c, Vector2.ZERO, Vector2(LEFT, 128), left)
	var o := Control.new()
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(o)
	var code := str(Game.online.get("code", ""))
	o.draw.connect(func() -> void:
		OrdersBoard._txt(o, Vector2(18, 27), "CALL SIGN", 13, UI.INK_SOFT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.narrow_font())
		OrdersBoard._txt(o, Vector2(18, 56), str(Game.online.get("name", "")), 24, UI.INK, 330.0, HORIZONTAL_ALIGNMENT_LEFT, UI.bold_font())
		o.draw_line(Vector2(18, 68), Vector2(LEFT - 18.0, 68), Color(UI.INK_SOFT, 0.5), 1.0)
		OrdersBoard._txt(o, Vector2(18, 88), "YOUR CODE FOR FRIENDS", 13, UI.INK_SOFT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.narrow_font())
		OrdersBoard._txt(o, Vector2(18, 116), Radio.show_code(code), 24, UI.INK_RED, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.mono_font()))
	var b := UI.button("Copy", UI.GOLD, Vector2(96, 36), 14)
	b.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(Radio.show_code(code))
		b.text = "Copied"
		b.create_tween().tween_callback(func() -> void: b.text = "Copy").set_delay(1.6))
	_at(b, Vector2(LEFT - 112.0, 82), Vector2.ZERO, left)


func _torches() -> void:
	var c := PanelContainer.new()
	var sb := UI.card()
	sb.set_content_margin_all(0)
	c.add_theme_stylebox_override("panel", sb)
	_at(c, Vector2(0, 138), Vector2(LEFT, 246), left)
	var o := Control.new()
	o.clip_contents = true
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(o)
	var l := Radio.torches()
	o.draw.connect(func() -> void:
		OrdersBoard._txt(o, Vector2(16, 28), "Torches on your ship", 17, UI.TEXT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.head_font())
		for i in Radio.MAX_TORCHES:
			var at := Vector2(40 + i * 73.0, 158)
			var on := i < l.size()
			draw_torch(o, at, 1.0 if on else 0.0, t + i * 1.7)
			if on:
				OrdersBoard._txt(o, Vector2(at.x - 36, 204), str(l[i]["name"]), 13, UI.TEXT, 72.0, HORIZONTAL_ALIGNMENT_CENTER)
		var tx := Radio.bonus_text()
		OrdersBoard._txt(o, Vector2(16, 232), "%s for fusions and hybrids" % tx if tx != "" else "Nobody has lit one yet - ask a friend", 15, UI.ORANGE if tx != "" else UI.SOFT, LEFT - 32.0))
	o.create_tween().set_loops().tween_callback(o.queue_redraw).set_delay(0.04)


## A torch in its holder; k = how much it burns
static func draw_torch(o: Control, at: Vector2, k: float, tm: float) -> void:
	# the holder on the wall
	o.draw_rect(Rect2(at + Vector2(-11, 14), Vector2(22, 9)), Retro.IRON)
	o.draw_rect(Rect2(at + Vector2(-11, 14), Vector2(22, 2)), Retro.STEEL)
	# the handle, narrower at the bottom, with a red band
	o.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -8), at + Vector2(6, -8), at + Vector2(4, 32), at + Vector2(-4, 32)]), Retro.BAKELITE.lightened(0.10))
	o.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -8), at + Vector2(-2, -8), at + Vector2(-1.5, 32), at + Vector2(-4, 32)]), Color(1, 1, 1, 0.08))
	o.draw_rect(Rect2(at + Vector2(-5.6, 0), Vector2(11.2, 5)), Retro.RED)
	# the bowl
	o.draw_colored_polygon(PackedVector2Array([at + Vector2(-15, -22), at + Vector2(15, -22), at + Vector2(8, -8), at + Vector2(-8, -8)]), Retro.BRASS.darkened(0.30))
	o.draw_colored_polygon(PackedVector2Array([at + Vector2(-15, -22), at + Vector2(-4, -22), at + Vector2(-3, -8), at + Vector2(-8, -8)]), Retro.BRASS.darkened(0.05))
	o.draw_line(at + Vector2(-15, -22), at + Vector2(15, -22), Retro.BRASS.lightened(0.15 if k > 0.0 else 0.0), 2.4, true)
	if k <= 0.0:
		return
	var flick := 0.90 + 0.10 * sin(tm * 9.0) * sin(tm * 5.3)
	for i in 7:
		o.draw_circle(at + Vector2(0, -44), (50.0 - i * 6.0) * flick, Color(1.0, 0.55, 0.20, 0.030 * k))
	for layer: Array in [[1.0, Color("#d8431c")], [0.74, Color("#f58a24")], [0.46, Color("#ffd071")], [0.22, Color("#fff4d2")]]:
		var s := float(layer[0]) * k
		var hgt := 50.0 * s * flick + 6.0
		var wid := 13.5 * s
		var pts := PackedVector2Array()
		for side: float in [-1.0, 1.0]:
			for q in 9:
				var u := q / 8.0 if side < 0.0 else 1.0 - q / 8.0
				if side > 0.0 and q == 0:
					continue
				var w := wid * sin(PI * pow(1.0 - u, 0.62) * 0.96 + 0.12) * (1.0 - u * 0.25)
				var sway := sin(tm * 7.0 - u * 3.6) * 5.5 * u * u + sin(tm * 11.3 - u * 6.0) * 2.0 * u
				pts.append(at + Vector2(side * maxf(w, 0.05) + sway, -21.0 - hgt * u))
		if Geometry2D.triangulate_polygon(pts).size() > 0:
			o.draw_colored_polygon(pts, Color(layer[1], 0.92))
	for i2 in 4:
		var u2 := fposmod(tm * 0.6 + i2 * 0.27, 1.0)
		o.draw_circle(at + Vector2(sin(tm * 3.0 + i2 * 2.1) * 9.0 * u2, -48.0 - u2 * 38.0), 1.5 * (1.0 - u2), Color(1.0, 0.75, 0.35, (1.0 - u2) * k))


func _team() -> void:
	var c := PanelContainer.new()
	var sb := UI.card()
	sb.set_content_margin_all(0)
	c.add_theme_stylebox_override("panel", sb)
	_at(c, Vector2(0, 394), Vector2(LEFT, 192), left)
	var o := Control.new()
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(o)
	var have := bool(Radio.st().get("army", false))
	var us: Array = []
	if have:
		for q: Variant in Radio.st().get("team", []):
			var u: Variant = Game.get_unit(int(q[0])) if typeof(q) == TYPE_ARRAY and q.size() == 3 else null
			if u != null:
				us.append(u)
	o.draw.connect(func() -> void:
		OrdersBoard._txt(o, Vector2(16, 28), "Your team for friends", 17, UI.TEXT, -1.0, HORIZONTAL_ALIGNMENT_LEFT, UI.head_font())
		if us.is_empty():
			for k in 2:
				OrdersBoard._txt(o, Vector2(16, 58 + k * 20.0), ["Choose five creatures and where they stand:", "your friends can fight them at any time."][k] if not have else ["Your team stands ready.", ""][k], 15, UI.SOFT, LEFT - 32.0)
		for i in us.size():
			var m := Vector2(42 + i * 72.0, 92)
			o.draw_set_transform(m + Vector2(0, 30), 0.0, Vector2(1.0, 0.3))
			o.draw_circle(Vector2.ZERO, 28.0, Color(0, 0, 0, 0.35), true, -1.0, true)
			o.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			CreatureSprites.draw(o, us[i], m, 25.0, 1.0, ""))
	if not us.is_empty():
		o.create_tween().set_loops().tween_callback(o.queue_redraw).set_delay(0.10)
	var b := UI.button("Change" if have else "Choose a team", UI.GOLD, Vector2(LEFT - 28.0, 38), 15)
	b.pressed.connect(func() -> void: main.show_station())
	_at(b, Vector2(14, 542), Vector2.ZERO, left)


# ------------------------------------------------------------------ right: the others
func _add_row() -> void:
	code_edit = _edit("Code of a friend, like ABCD-2345", 12, 330.0)
	_at(code_edit, Vector2(LX, 44))
	var b := UI.primary("Ask", UI.GOLD, Vector2(96, 44), 16)
	_at(b, Vector2(LX + 340, 44))
	note = UI.wrap_label("", 14, UI.GOLD, 330)
	_at(note, Vector2(LX + 450, 46))
	var go := func() -> void:
		var code := Radio.clean_code(code_edit.text)
		if code.length() != 8:
			_say("A code has 8 letters and digits.", true)
			return
		b.disabled = true
		Radio.me.ask("add", {"code": code}, func(d: Dictionary) -> void:
			if not is_instance_valid(b):
				return
			b.disabled = false
			if d.has("error"):
				_say(str(d["text"]), true)
				return
			code_edit.text = ""
			var nm := Radio._word(d.get("name", "?"), 16)
			_say("%s is your friend now!" % nm if d.get("friends") == true else "Asked %s. They have to say yes." % nm)
			Radio.me._syncing = false
			Radio.me.sync())
	b.pressed.connect(go)
	code_edit.text_submitted.connect(func(_s: String) -> void: go.call())


## News while the page is open
func told(title: String, text: String) -> void:
	Snd.ui("order_done", 0.6, 1.2)
	if note != null and is_instance_valid(note) and _joined_view:
		_say("%s: %s" % [title, text] if not title.ends_with("your friend") else title + ".")


func _say(text: String, bad := false) -> void:
	note.text = text
	note.add_theme_color_override("font_color", UI.RED.lightened(0.2) if bad else UI.GOLD)


func _row(h: float, picked := false) -> Control:
	var p := PanelContainer.new()
	var sb := UI.card(picked, UI.ORANGE)
	sb.set_content_margin_all(0)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(W - LX - 14.0, h)
	var o := Control.new()
	o.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(o)
	p.set_meta("o", o)
	return p


func _ask_row(f: Dictionary) -> Control:
	var p := _row(58, true)
	var o: Control = p.get_meta("o")
	_at(UI.label("%s wants to be your friend" % f["name"], 17, UI.TEXT), Vector2(18, 14), Vector2.ZERO, o)
	var yes := UI.primary("Yes", UI.GREEN, Vector2(100, 38), 15)
	yes.pressed.connect(func() -> void: _answer(f, true))
	_at(yes, Vector2(540, 10), Vector2.ZERO, o)
	var no := UI.button("No", UI.GREY.lightened(0.3), Vector2(90, 38), 15)
	no.pressed.connect(func() -> void: _answer(f, false))
	_at(no, Vector2(650, 10), Vector2.ZERO, o)
	return p


func _answer(f: Dictionary, yes: bool) -> void:
	Radio.me.ask("answer", {"code": f["code"], "yes": yes}, func(d: Dictionary) -> void:
		if not is_inside_tree():
			return
		if d.has("error"):
			_say(str(d["text"]), true)
		elif yes:
			_say("%s is your friend now!" % f["name"])
		Radio.me._syncing = false
		Radio.me.sync())


func _asked_row(f: Dictionary) -> Control:
	var p := _row(40)
	var o: Control = p.get_meta("o")
	_at(UI.label("Waiting for %s to say yes" % f["name"], 15, UI.SOFT), Vector2(18, 8), Vector2.ZERO, o)
	return p


static func ago(seen: float) -> String:
	var s := maxf(0.0, Game.now() - seen)
	if s < 200.0:
		return "here now"
	if s < 3600.0:
		return "%d min ago" % int(s / 60.0)
	if s < 86400.0:
		return "%d h ago" % int(s / 3600.0)
	return "%d day%s ago" % [int(s / 86400.0), "" if s < 172800.0 else "s"]


func _friend_row(f: Dictionary) -> Control:
	var p := _row(112)
	var o: Control = p.get_meta("o")
	var code := str(f["code"])
	var u := Radio.unit_in(f.get("face", {}), -100000 - absi(hash(code)) % 900000)
	var pts := int(f["points"])
	var r := Radio.rank(pts)
	var top := r >= Radio.RANKS.size() - 1
	var lo := int(Radio.RANKS[r][0])
	var hi := lo + 1 if top else int(Radio.RANKS[r + 1][0])
	var here := Game.now() - float(f["seen"]) < 200.0
	o.draw.connect(func() -> void:
		var col := UI.GOLD
		if not u.is_empty():
			col = Color(Game.planet(Game.planet_index(str(u["species"][0])))["accent"])
		var m := Vector2(62, 56)
		for q in 8:
			o.draw_circle(m, 52.0 - q * 5.6, Color(col, 0.035))
		o.draw_set_transform(m + Vector2(0, 38), 0.0, Vector2(1.0, 0.3))
		o.draw_circle(Vector2.ZERO, 34.0, Color(0, 0, 0, 0.35), true, -1.0, true)
		o.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# (only creatures you can see are built and moved)
		if not u.is_empty() and scroll.get_global_rect().intersects(o.get_global_rect()):
			CreatureSprites.draw(o, u, m, 32.0, 1.0, "")
		OrdersBoard._txt(o, Vector2(126, 32), str(f["name"]), 20, UI.TEXT, 210.0, HORIZONTAL_ALIGNMENT_LEFT, UI.head_font())
		if here:
			o.draw_circle(Vector2(132, 49), 4.0, Color("#9fd07a"), true, -1.0, true)
		OrdersBoard._txt(o, Vector2(142 if here else 126, 54), ago(float(f["seen"])), 14, Color("#9fd07a") if here else UI.SOFT)
		# the planets this friend has freed
		for n in 9:
			var on := n <= int(f["freed"])
			o.draw_circle(Vector2(132 + n * 15.0, 70), 5.0 if n < 8 else 6.5, Color(Game.planet(n)["accent"]) if on else Color(1, 1, 1, 0.10), true, -1.0, true)
		# the friendship
		OrdersBoard._txt(o, Vector2(126, 98), str(Radio.RANKS[r][1]), 14, UI.ORANGE, 96.0)
		var bar := Rect2(214, 89, 118, 8)
		o.draw_rect(bar, Color(1, 1, 1, 0.10))
		o.draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 if top else (pts - lo) / float(hi - lo)), 8)), UI.ORANGE)
		OrdersBoard._txt(o, Vector2(346, 32), "This week", 13, UI.SOFT, 84.0, HORIZONTAL_ALIGNMENT_CENTER)
		OrdersBoard._txt(o, Vector2(346, 60), "%d : %d" % [f["wins"], f["losses"]], 22, UI.TEXT, 84.0, HORIZONTAL_ALIGNMENT_CENTER, UI.head_font())
		OrdersBoard._txt(o, Vector2(346, 80), "you : %s" % f["name"], 12, UI.SOFT, 84.0, HORIZONTAL_ALIGNMENT_CENTER))
	if not u.is_empty():
		o.create_tween().set_loops().tween_callback(o.queue_redraw).set_delay(0.10)
	var lit := float(f["lit"]) > Game.now()
	var tb := UI.button("Torch burns" if lit else "Light a torch", UI.ORANGE, Vector2(148, 40), 15) if lit else UI.primary("Light a torch", UI.ORANGE, Vector2(148, 40), 15)
	tb.disabled = lit
	if lit:
		tb.tooltip_text = "You can light the next one in %s" % Game.time_text(float(f["lit"]) - Game.now())
	tb.pressed.connect(func() -> void:
		tb.disabled = true
		Radio.me.light(code, func(d: Dictionary) -> void:
			if not is_inside_tree():
				return
			if d.has("error"):
				_say(str(d["text"]), true)
			else:
				Snd.ui("fuse_start", 0.6)
				_say("Your torch burns on the ship of %s for a day." % f["name"])
			_fill()))
	_at(tb, Vector2(444, 12), Vector2.ZERO, o)
	var fb := UI.button("Fight", UI.GOLD, Vector2(148, 38), 15)
	fb.disabled = not bool(f["army"])
	fb.tooltip_text = "" if bool(f["army"]) else "%s has not left a team yet" % f["name"]
	fb.pressed.connect(func() -> void:
		fb.disabled = true
		_say("Calling %s..." % f["name"])
		main.show_duel(code, func(text: String) -> void:
			if is_inside_tree():
				_say(text, true)
				_fill()))
	_at(fb, Vector2(444, 60), Vector2.ZERO, o)
	var mb := UI.button("Message", UI.CYAN, Vector2(118, 40), 14)
	mb.pressed.connect(func() -> void: _messages(f, mb))
	_at(mb, Vector2(604, 12), Vector2.ZERO, o)
	var rb := UI.button("Sure?" if _sure == code else "Remove", UI.RED.lerp(UI.GREY, 0.5), Vector2(118, 38), 13)
	rb.pressed.connect(func() -> void:
		if _sure != code:
			_sure = code
			_fill()
			return
		_sure = ""
		Radio.me.ask("remove", {"code": code}, func(_d: Dictionary) -> void:
			Radio.me._syncing = false
			Radio.me.sync()))
	_at(rb, Vector2(604, 60), Vector2.ZERO, o)
	return p


## The six messages, beside the button
func _messages(f: Dictionary, from: Control) -> void:
	if is_instance_valid(menu):
		menu.queue_free()
	var cover := Control.new()
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cover)
	menu = cover
	cover.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			cover.queue_free())
	var p := UI.panel(UI.CYAN)
	cover.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	p.add_child(vb)
	vb.add_child(UI.caption("To %s" % f["name"], UI.CYAN))
	for i in Radio.SIGNALS.size():
		var b := UI.button(str(Radio.SIGNALS[i]), UI.CYAN, Vector2(300, 38), 15)
		b.pressed.connect(func() -> void:
			cover.queue_free()
			Radio.me.ask("signal", {"code": f["code"], "n": i}, func(d: Dictionary) -> void:
				if is_inside_tree():
					_say(str(d["text"]) if d.has("error") else "Sent to %s." % f["name"], d.has("error"))))
		vb.add_child(b)
	p.reset_size()
	var at := from.get_global_rect()
	var sz := p.get_combined_minimum_size()
	p.position = Vector2(clampf(at.end.x - sz.x, 8, 1272 - sz.x), clampf(at.end.y + 6.0, 8, 712 - sz.y))


func _nobody() -> void:
	var c := PanelContainer.new()
	UI.paper(c, func() -> Array: return [0, UI.INK_RED], 24.0)
	c.custom_minimum_size = Vector2(W - LX - 14.0, 0)
	list.add_child(c)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	c.add_child(vb)
	vb.add_child(UI.label("Nobody on your frequency yet", 24, UI.INK))
	vb.add_child(UI.wrap_label("Send your code to a friend, or type theirs above. As soon as one of you has said yes, you can:", 17, UI.INK, 700))
	for l: String in ["light a torch on each other's ship - each makes fusions and hybrids 3 % more likely for a day",
			"fight each other's teams - both are made equally strong, and nobody has to wait for the other",
			"grow a friendship: from Contact to Family, with shards for every step"]:
		vb.add_child(UI.wrap_label("·  " + l, 16, UI.INK_SOFT, 700))
	vb.add_child(UI.wrap_label("Everybody who plays needs the game on their own computer: %s" % Radio.SITE.trim_prefix("https://").trim_suffix("/"), 15, UI.INK_RED, 700))


## At the end of the list: everything about you can be deleted
func _leave_row() -> Control:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.custom_minimum_size = Vector2(W - LX - 14.0, 0)
	var off := UI.button("Sure? Everything about you is deleted there" if _sure == "leave" else "Leave the radio and delete my data", UI.GREY.lightened(0.1), Vector2(330, 34), 13)
	off.modulate.a = 0.75
	off.pressed.connect(_leave)
	hb.add_child(off)
	return hb


func _leave() -> void:
	if _sure != "leave":
		_sure = "leave"
		_fill()
		return
	_sure = ""
	Radio.me.leave(func(d: Dictionary) -> void:
		if not is_inside_tree():
			return
		if d.has("error"):
			_say(str(d["text"]), true)
		else:
			_build())


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
