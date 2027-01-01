class_name Armoury
extends Control
## The armoury of the ship: one piece of armour from every planet (ArenaSim.GEAR). You learn to make it by
## carrying three different animals of the planet up, and every piece exists once - so who wears it matters.
## Above the eight pieces, below your creatures: click one, then give it a piece.

const PER := 8
var who: Variant = null              # the chosen creature
var page := 0
var grid: GridContainer
var strip: HBoxContainer
var more: Button
var money: Label
var t := 0.0


static func open(parent: Node, u: Variant = null) -> Armoury:
	var a := Armoury.new()
	a.who = u
	parent.add_child(a)
	return a


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.02, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := UI.panel(UI.GOLD)
	p.position = Vector2(40, 18)
	p.custom_minimum_size = Vector2(1200, 660)
	add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	p.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)
	var tl := UI.label("Armoury", 28, UI.GOLD)
	tl.add_theme_font_override("font", UI.head_font())
	head.add_child(tl)
	var cap := UI.caption("ОРУЖЕЙНАЯ", UI.SOFT)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(cap)
	head.add_child(UI.icon("shard", 22.0))
	money = UI.label("", 18, UI.TEXT)
	head.add_child(money)
	head.add_child(UI.info_button("Armour", "Every planet has one piece of armour. Carry %d different animals of the planet up to the ship and you know how it is made; then it costs shards.\n\nA creature wears one piece at a time. It changes how it fights, not what it costs in a battle." % Game.GEAR_KINDS, UI.GOLD))
	var x := UI.button("Close", UI.CYAN, Vector2(100, 34), 14)
	x.pressed.connect(queue_free)
	head.add_child(x)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	strip = HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(strip)
	more = UI.button("More  ›", UI.CYAN, Vector2(84, 112), 14)
	more.pressed.connect(func() -> void:
		page += 1
		_fill())
	row.add_child(more)
	if who == null and not _crew().is_empty():
		who = _crew()[0]
	elif who != null:
		for i in _crew().size():
			if int(_crew()[i]["id"]) == int(who["id"]):
				page = i / PER
	_fill()


func _crew() -> Array:
	var l: Array = Game.units.duplicate()
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Game.unit_value(a) > Game.unit_value(b) if Game.unit_value(a) != Game.unit_value(b) else int(a["id"]) < int(b["id"]))
	return l


func _process(delta: float) -> void:
	t += delta


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
		get_viewport().set_input_as_handled()
		queue_free()


func _fill() -> void:
	money.text = Game.shards_text()
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for c2 in strip.get_children():
		strip.remove_child(c2)
		c2.queue_free()
	for n in 8:
		_piece(str(Game.PLANETS[n]["id"]))
	var l := _crew()
	var pages := maxi(1, ceili(l.size() / float(PER)))
	page = posmod(page, pages)
	more.visible = pages > 1
	for u: Dictionary in l.slice(page * PER, (page + 1) * PER):
		_card(u)


## One of the eight pieces
func _piece(pid: String) -> void:
	var g: Dictionary = ArenaSim.GEAR[pid]
	var pl: Dictionary = Game.planet(Game.planet_index(pid))
	var have: bool = Game.gear.has(pid)
	var known := Game.gear_kinds(pid) >= Game.GEAR_KINDS
	var box := UI.panel(Color(pl["accent"]) if have else UI.GREY)
	box.custom_minimum_size = Vector2(275, 206)
	grid.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	box.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	vb.add_child(top)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(84, 92)
	pic.draw.connect(func() -> void: draw_plate(pic, pid, Vector2(42, 46), 40.0, have or known))
	top.add_child(pic)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	top.add_child(tv)
	tv.add_child(UI.label(str(g["name"]), 18, UI.TEXT if have or known else UI.SOFT))
	tv.add_child(UI.label(str(pl["name"]), 13, Color(pl["accent"])))
	vb.add_child(UI.wrap_label(str(g["desc"]), 13, UI.TEXT if have or known else UI.SOFT, 250))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(fill)
	if not have:
		if not known:
			vb.add_child(UI.wrap_label("%d of %d different animals of %s brought up" % [Game.gear_kinds(pid), Game.GEAR_KINDS, pl["name"]], 13, UI.ORANGE, 250))
			return
		var b := UI.button("Make it  ·  %d shards" % Game.gear_price(pid), UI.GOLD, Vector2(250, 36), 14)
		b.disabled = Game.can_make_gear(pid) != ""
		b.tooltip_text = Game.can_make_gear(pid)
		b.pressed.connect(func() -> void:
			if Game.make_gear(pid):
				Snd.ui("stamp", 0.9)
				if who != null and Game.gear_of(who) == "":
					Game.wear(pid, int(who["id"]))
			_fill())
		vb.add_child(b)
		return
	var on: Variant = Game.get_unit(int(Game.gear[pid])) if int(Game.gear[pid]) >= 0 else null
	var mine: bool = on != null and who != null and int(on["id"]) == int(who["id"])
	vb.add_child(UI.label("worn by %s" % on["name"] if on != null else "hangs on the wall", 13, UI.GREEN if on != null else UI.SOFT))
	var b2 := UI.button("Take it off" if mine else "Give it to %s" % (who["name"] if who != null else "..."), UI.CYAN if mine else UI.GOLD, Vector2(250, 36), 14)
	b2.disabled = who == null
	b2.pressed.connect(func() -> void:
		Snd.ui("clank", 0.5, 1.2)
		Game.wear(pid, -1 if mine else int(who["id"]))
		_fill())
	vb.add_child(b2)


## A creature to choose
func _card(u: Dictionary) -> void:
	var b := UI.button("", UI.GOLD if who != null and int(u["id"]) == int(who["id"]) else UI.GREY.lightened(0.3), Vector2(128, 112), 12)
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(c)
	var g := Game.gear_of(u)
	c.draw.connect(func() -> void:
		c.draw_circle(Vector2(64, 46), 38.0, Color(0.93, 0.88, 0.76, 0.16), true, -1.0, true)
		CreatureSprites.draw(c, u, Vector2(64, 50), 29.0, 1.0, "")
		c.draw_string(UI.bold_font(), Vector2(4, 103), str(u["name"]), HORIZONTAL_ALIGNMENT_CENTER, 120, UI.fs(13), UI.TEXT)
		var n := Game.elements(u)
		for i in n:
			c.draw_circle(Vector2(16, 18 + i * 13), 5.0, BattleFX.col(str(u["species"][i])), true, -1.0, true)
		if g != "":
			draw_plate(c, g, Vector2(106, 26), 17.0, true))
	b.create_tween().set_loops().tween_callback(c.queue_redraw).set_delay(0.12)
	b.pressed.connect(func() -> void:
		who = u
		_fill())
	strip.add_child(b)


## A breastplate with the sign of its planet
static func draw_plate(ci: CanvasItem, pid: String, c: Vector2, r: float, on: bool) -> void:
	var pl: Dictionary = Game.planet(Game.planet_index(pid))
	var col := Color(pl["color"]).lerp(Color("#8d8a82"), 0.25) if on else Color("#47443f")
	var half: Array = [Vector2(0.20, -0.86), Vector2(0.46, -1.0), Vector2(0.86, -0.78), Vector2(1.0, -0.40), Vector2(0.74, -0.26), Vector2(0.80, 0.18), Vector2(0.62, 0.66), Vector2(0.28, 0.92), Vector2(0.0, 1.0)]
	var pts := PackedVector2Array()
	pts.append(c + Vector2(0, -0.66) * r)
	for p: Vector2 in half:
		pts.append(c + p * r)
	for i in range(half.size() - 2, -1, -1):
		pts.append(c + Vector2(-half[i].x, half[i].y) * r)
	var shadow := PackedVector2Array()
	for p2 in pts:
		shadow.append(p2 + Vector2(0.05, 0.08) * r)
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	var cols := PackedColorArray()
	for p3 in pts:
		cols.append(col.lightened(0.30).lerp(col.darkened(0.45), clampf((p3.y - c.y) / r * 0.5 + 0.5 + (p3.x - c.x) / r * 0.18, 0.0, 1.0)))
	ci.draw_polygon(pts, cols)
	pts.append(pts[0])
	ci.draw_polyline(pts, col.darkened(0.62), maxf(1.0, r * 0.06), true)
	# the ridge, the ribs, the rivets
	ci.draw_line(c + Vector2(0, -0.62) * r, c + Vector2(0, 0.95) * r, col.darkened(0.5), maxf(1.0, r * 0.04), true)
	if r > 24.0:
		for s: float in [-1.0, 1.0]:
			for i in 3:
				ci.draw_line(c + Vector2(0.16 * s, 0.42 + i * 0.16) * r, c + Vector2((0.62 - i * 0.12) * s, 0.34 + i * 0.16) * r, col.darkened(0.45), r * 0.035, true)
			for q: Vector2 in [Vector2(0.84, -0.5), Vector2(0.5, -0.84), Vector2(0.66, 0.06)]:
				ci.draw_circle(c + Vector2(q.x * s, q.y) * r, r * 0.05, col.lightened(0.5), true, -1.0, true)
	if on:
		Art.draw_strength_icon(ci, str(pl["strength"]), c + Vector2(0, -0.14) * r, r * 0.36)
