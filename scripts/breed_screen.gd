class_name BreedScreen
extends Control
## The hybreeding lab on your ship: pick parent 1 in the left column and parent 2 in the right column.
## Characters of the same species as the parent picked on the other side are darkened
## (they can't be bred together). The lab in the middle shows the result and the timer.

const COL_W := 380.0
const LVL_W := 92.0           # the level box at the right end of each row

var main
var stars: Array
var t := 0.0
var pick := [-1, -1]          # unit ids of parent 1 and parent 2
var rows := [{}, {}]          # per column: unit id -> row PanelContainer
var lvl_cols := [{}, {}]      # per column: unit id -> the row's level box (level + level-up button)
var lists: Array = []         # the two VBoxContainers
var art_nodes: Array = []
var lab_box: VBoxContainer
var progress: ProgressBar
var progress_label: Label
var hurry_b: Button


func _ready() -> void:
	var sk := Cosmos.sky(Vector2(0.5, -0.1), 0.7)
	sk.show_behind_parent = true
	add_child(sk)
	stars = Art.make_stars(200, Vector2(1280, 720), 5)
	main.make_top_bar(self, "breed")

	for side in 2:
		var x := 16.0 if side == 0 else 1280.0 - 16.0 - COL_W
		var title := UI.label("Parent %d" % (side + 1), 22, UI.CYAN if side == 0 else UI.PINK)
		title.position = Vector2(x + 6, 62)
		add_child(title)
		var frame := UI.panel(UI.CYAN if side == 0 else UI.PINK)
		frame.position = Vector2(x, 96)
		frame.custom_minimum_size = Vector2(COL_W, 608)
		frame.size = Vector2(COL_W, 608)
		add_child(frame)
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(COL_W - 28, 580)
		frame.add_child(scroll)
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 6)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		lists.append(list)

	var lab := UI.panel(UI.GOLD)
	lab.position = Vector2(16 + COL_W + 14, 62)
	lab.custom_minimum_size = Vector2(1280 - 2 * (16 + COL_W + 14), 642)
	add_child(lab)
	lab_box = VBoxContainer.new()
	lab_box.add_theme_constant_override("separation", 8)
	lab.add_child(lab_box)

	_build_lists()
	_update_lab()
	Game.hatched.connect(_on_hatched)
	Game.breeding_ready.connect(_on_ready)
	Game.acknowledge_ready()          # being in the lab counts as having seen it
	UI.guide_button(self, "Hybreeding",
		"Pick parent 1 on the left and parent 2 on the right: different elements, both level 4 or more (feed them to level up).\n\nAn egg needs hours: up to 6 with two elements, about 11 with three, a whole day with four. If you are unlucky a copy of one parent grows instead - that goes much faster, so the clock tells you. Higher levels give better chances.",
		UI.GOLD, Vector2(774, 72), Vector2(510, 112), 356.0)


## The egg became ready while the lab is open: show it right away
func _on_ready() -> void:
	Game.acknowledge_ready()
	_update_lab()


func _process(delta: float) -> void:
	t += delta
	for a in art_nodes:
		if is_instance_valid(a):
			a.queue_redraw()
	if Game.is_breeding() and not Game.is_ready_to_hatch() and is_instance_valid(progress):
		var total: float = Game.breeding["total"]
		progress.value = 1.0 - Game.breeding_left() / total
		progress_label.text = "%s left" % Game.time_text(Game.breeding_left())
		if is_instance_valid(hurry_b):
			hurry_b.text = "Finish now  ·  %d shards" % Game.hurry_price(Game.breeding_left())
			hurry_b.disabled = Game.shards < Game.hurry_price(Game.breeding_left())
	queue_redraw()




func _art(u: Dictionary, box_size: Vector2, r: float, badge := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = box_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): Art.draw_unit(c, u, c.size / 2.0 + Vector2(0, 3), r, 0, t, 1.0, "", badge))
	art_nodes.append(c)
	return c


static func _same_species(a: Dictionary, b: Dictionary) -> bool:
	var sa: Array = a["species"].duplicate()
	var sb: Array = b["species"].duplicate()
	sa.sort()
	sb.sort()
	return sa == sb


# ------------------------------------------------------------------ the two columns
func _build_lists() -> void:
	art_nodes.clear()
	var list_units: Array = Game.units.duplicate()
	list_units.sort_custom(func(a, b): return Game.unit_value(a) > Game.unit_value(b) if Game.unit_value(a) != Game.unit_value(b) else a["id"] < b["id"])
	for side in 2:
		for c in lists[side].get_children():
			c.queue_free()
		rows[side] = {}
		lvl_cols[side] = {}
		for u in list_units:
			var row := PanelContainer.new()
			row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			# (Dec 24) the files of the crew: cards of paper, the chosen one framed in red
			row.set_meta("on", false)
			UI.paper(row, func() -> Array: return [1 if bool(row.get_meta("on")) else 0, UI.INK_RED if bool(row.get_meta("on")) else UI.INK_SOFT], 7.0)
			var hb := HBoxContainer.new()
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_theme_constant_override("separation", 10)
			row.add_child(hb)
			hb.add_child(_art(u, Vector2(80, 80), minf(Art.unit_radius(u, 24.0), 30.0)))
			var info := VBoxContainer.new()
			info.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info.add_theme_constant_override("separation", 0)
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(info)
			var nl := UI.label(str(u["name"]), 16, UI.INK)
			nl.clip_text = true
			nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nl.custom_minimum_size = Vector2(120, 0)
			info.add_child(nl)
			var sl := UI.label(Game.species_name(u), 13, UI.INK_SOFT)
			sl.clip_text = true
			sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sl.custom_minimum_size = Vector2(120, 0)
			info.add_child(sl)
			info.add_child(UI.strength_row(u["strengths"], 24.0))
			# level, and (below the breeding level) a level-up button right here in the row
			var lc := VBoxContainer.new()
			lc.custom_minimum_size = Vector2(LVL_W, 0)
			lc.alignment = BoxContainer.ALIGNMENT_CENTER
			lc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lc.add_theme_constant_override("separation", 4)
			hb.add_child(lc)
			lvl_cols[side][u["id"]] = lc
			_fill_level(lc, u)
			row.gui_input.connect(_on_row_input.bind(side, u["id"]))
			lists[side].add_child(row)
			rows[side][u["id"]] = row
	_style_rows()


## The level box of a row: "Lv 2 / 4" and a button to level up by one for shards
func _fill_level(lc: VBoxContainer, u: Dictionary) -> void:
	for c in lc.get_children():
		lc.remove_child(c)
		c.queue_free()
	var lvl := Game.level(u)
	var at_breed := lvl >= Game.BREED_MIN_LEVEL
	var l := UI.label(("Lv %d" % lvl) if at_breed else ("Lv %d / %d" % [lvl, Game.BREED_MIN_LEVEL]), 14, UI.INK_GREEN if at_breed else UI.INK_RED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lc.add_child(l)
	if at_breed:
		return
	var b := UI.feed_button(u, "Feed  ·  %d" % Game.feed_price(u), Vector2(LVL_W, 32), 12)
	var why := Game.can_feed(u)
	b.disabled = why != ""
	b.tooltip_text = why if why != "" else "Feed for %d shards - %d feedings make level %d" % [Game.feed_price(u), Game.FEEDS_PER_LEVEL, lvl + 1]
	b.pressed.connect(func(): _feed(u))
	lc.add_child(b)


## Feeds a creature once, right here (4 feedings = 1 level), and updates its rows and the lab
func _feed(u: Dictionary) -> void:
	if Game.feed(u):
		_refresh_levels()
		_update_lab()


## Updates every row's level box (shards changed, so other buttons may be (un)affordable now)
func _refresh_levels() -> void:
	for side in 2:
		for id in lvl_cols[side]:
			var u = Game.get_unit(id)
			if u != null and is_instance_valid(lvl_cols[side][id]):
				_fill_level(lvl_cols[side][id], u)


## Highlight the picked parents, darken everything that can't be picked
func _style_rows() -> void:
	for side in 2:
		var other = Game.get_unit(pick[1 - side])
		for id in rows[side]:
			var row: PanelContainer = rows[side][id]
			var u = Game.get_unit(id)
			var blocked := _is_blocked(side, u, other)
			var picked: bool = pick[side] == id
			row.set_meta("on", picked)
			row.queue_redraw()
			row.modulate = Color(0.42, 0.40, 0.37) if blocked else Color.WHITE
			row.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if blocked else Control.CURSOR_POINTING_HAND


func _is_blocked(side: int, u, other) -> bool:
	if u == null or other == null:
		return false
	return u["id"] == other["id"] or _same_species(u, other)


func _on_row_input(event: InputEvent, side: int, id: int) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _is_blocked(side, Game.get_unit(id), Game.get_unit(pick[1 - side])):
		return
	pick[side] = -1 if pick[side] == id else id
	_style_rows()
	_update_lab()


# ------------------------------------------------------------------ lab (middle)
func _update_lab() -> void:
	for c in lab_box.get_children():
		if c is Control and art_nodes.has(c):
			art_nodes.erase(c)
		c.queue_free()
	progress = null
	lab_box.add_child(UI.label("Hybreeding lab", 26, UI.GOLD))
	lab_box.add_child(UI.label("Hybreeding energy: %d" % Game.breed_charges, 17, UI.GOLD))

	if Game.is_breeding():
		_show_growing()
		return

	var a = Game.get_unit(pick[0])
	var b = Game.get_unit(pick[1])
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	lab_box.add_child(row)
	var pair := [a, b]
	for i in 2:
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(170, 130)
		if pair[i] == null:
			var q := UI.label("?", 56, UI.GREY)
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(q)
			var l := UI.label("pick parent %d" % (i + 1), 14, UI.SOFT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(l)
		else:
			var pu: Dictionary = pair[i]
			box.add_child(_art(pu, Vector2(170, 96), Art.unit_radius(pu, 30.0)))
			var l := UI.label(pu["name"], 15)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(l)
			# below the breeding level: feed it right here (4 feedings = 1 level)
			if Game.level(pu) < Game.BREED_MIN_LEVEL:
				var fl := UI.label("Lv %d / %d" % [Game.level(pu), Game.BREED_MIN_LEVEL], 12, UI.ORANGE)
				fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				box.add_child(fl)
				var lb := UI.feed_button(pu, "Feed  ·  %d shards" % Game.feed_price(pu), Vector2(170, 34), 13)
				var fwhy := Game.can_feed(pu)
				lb.disabled = fwhy != ""
				lb.tooltip_text = fwhy
				lb.pressed.connect(func(): _feed(pu))
				box.add_child(lb)
		row.add_child(box)
		if i == 0:
			row.add_child(UI.label("+", 36, UI.PINK))

	var err := Game.can_breed(a, b)
	_cradle(a, b, err == "", 0.0)
	if err == "":
		var child_el := Game.child_elements(a, b)
		var chance := Game.hybrid_chance(a, b)
		lab_box.add_child(UI.label("Chance of a new hybrid: %d%%" % int(round(chance * 100)), 18, UI.GREEN if chance >= 0.6 else UI.GOLD))
		if Radio.bonus() > 0.0:
			lab_box.add_child(UI.label(Radio.bonus_text(), 13, UI.ORANGE))
		var short := minf(Game.egg_hours(a["species"]), Game.egg_hours(b["species"]))
		lab_box.add_child(UI.label("%d elements: %s in the egg  ·  a copy of a parent: %s" % [child_el.size(), Game.time_text(Game.egg_hours(child_el) * 3600.0), Game.time_text(short * 3600.0)], 14, UI.TEXT))
		lab_box.add_child(UI.strength_row(Game.strengths_of(child_el), 38.0))
	else:
		lab_box.add_child(UI.wrap_label(err, 14, UI.SOFT, 400))

	var breed_b := UI.button("Breed!", UI.PINK, Vector2(400, 48), 20)
	breed_b.disabled = err != ""
	breed_b.pressed.connect(_on_breed)
	lab_box.add_child(breed_b)
	_add_sell_buttons()


## Sell a picked creature for breeding energy (click twice to be sure)
func _add_sell_buttons() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	lab_box.add_child(row)
	var any := false
	for side in 2:
		var u = Game.get_unit(pick[side])
		if u == null:
			continue
		any = true
		var b := UI.button("Sell %s: +%d energy" % [u["name"], Game.SELL_ENERGY], UI.GOLD, Vector2(196, 40), 13)
		var why := Game.can_sell(u)
		b.disabled = why != ""
		b.tooltip_text = why if why != "" else "The creature leaves your army for good."
		b.pressed.connect(func():
			if not b.has_meta("sure"):
				b.set_meta("sure", true)
				b.text = "Really sell %s?" % u["name"]
				UI.set_button_color(b, UI.RED)
				return
			Game.sell_unit(u)
			pick = [-1, -1]
			_build_lists()
			_update_lab())
		row.add_child(b)


func _on_breed() -> void:
	var a = Game.get_unit(pick[0])
	var b = Game.get_unit(pick[1])
	if Game.can_breed(a, b) != "":
		return
	Game.breed(a, b)
	pick = [-1, -1]
	_style_rows()
	_update_lab()


## The lab while a creature is growing (or ready to hatch)
func _show_growing() -> void:
	if Game.is_ready_to_hatch():
		_show_ready()
		return
	var br: Dictionary = Game.breeding
	var a = Game.get_unit(int(br["a"]))
	var b = Game.get_unit(int(br["b"]))
	lab_box.add_child(HSeparator.new())
	lab_box.add_child(UI.label("A new creature is growing", 20, UI.PINK))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	lab_box.add_child(row)
	var pair := [a, b]
	for i in 2:
		if pair[i] != null:
			row.add_child(_art(pair[i], Vector2(150, 96), Art.unit_radius(pair[i], 30.0)))
		if i == 0:
			row.add_child(UI.label("+", 36, UI.PINK))
	_cradle(a, b, true, 1.0)
	# the clock tells it: hours and hours = something new is growing in there
	var line := "Chance of a new hybrid: %d%%" % int(round(float(br.get("chance", 0.3)) * 100))
	var lc := UI.GOLD
	if br.has("worked"):
		var worked := bool(br["worked"])
		var n := (br["els"] as Array).size()
		line = ("It worked! Something with %d elements is growing - that takes its time." % n) if worked else "A quick one: it is going to be a copy of a parent."
		lc = UI.GREEN if worked else UI.SOFT
	lab_box.add_child(UI.wrap_label(line, 16, lc, 400))
	progress = ProgressBar.new()
	progress.min_value = 0.0
	progress.max_value = 1.0
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(400, 22)
	UI.bar_styles(progress, UI.PINK)
	lab_box.add_child(progress)
	progress_label = UI.label("", 18, UI.TEXT)
	lab_box.add_child(progress_label)
	hurry_b = UI.button("", UI.SHARD, Vector2(400, 40), 15)
	hurry_b.tooltip_text = "Shards heat the cradle: the egg is ready at once"
	hurry_b.pressed.connect(func(): Game.hurry_egg())
	lab_box.add_child(hurry_b)


## The egg is ready: a glowing egg and the Hatch button
func _show_ready() -> void:
	var br: Dictionary = Game.breeding
	lab_box.add_child(HSeparator.new())
	lab_box.add_child(UI.label("Breeding complete!", 22, UI.GOLD))
	var egg := Control.new()
	egg.custom_minimum_size = Vector2(400, 150)
	egg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	egg.draw.connect(func():
		Art.draw_icon(egg, "egg", egg.size / 2.0, 52.0, Color.WHITE, t))
	art_nodes.append(egg)
	lab_box.add_child(egg)
	lab_box.add_child(UI.label("%s" % ("Something new is moving in there" if bool(br.get("worked", false)) else "Ready to hatch!"), 15, UI.TEXT))
	var hb := UI.button("Hatch!", UI.GOLD, Vector2(400, 54), 22)
	hb.pressed.connect(func(): Game.hatch_now())
	lab_box.add_child(hb)


## (Dec 24) The cradle: the light of both parents runs into it in two strands and winds up around the
## glass; the brighter, the further the new creature has grown
func _cradle(a, b, on: bool, grow: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(400, 168)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cols := []
	for u in [a, b]:
		cols.append(Color("#5a6478") if u == null else Color(Game.PLANETS[Game.planet_index(str(u["species"][0]))]["accent"]).lerp(Color.WHITE, 0.15))
	c.draw.connect(func():
		var m := c.size * 0.5
		for i in 7:
			c.draw_circle(m, 92.0 - i * 11.0, Color((cols[0] as Color).lerp(cols[1], 0.5), (0.050 if on else 0.018) * (0.8 + 0.2 * sin(t * 2.0))))
		for s in 2:
			var sx := -1.0 if s == 0 else 1.0
			var col: Color = cols[s]
			for w in 3:
				var pts := PackedVector2Array()
				var pc := PackedColorArray()
				for i in 40:
					var k := i / 39.0
					var x := m.x + sx * lerpf(196.0, 40.0, k)
					var y := m.y - 74.0 + 74.0 * smoothstep(0.0, 0.8, k) + sin(k * 9.0 - t * 2.6 + w * 2.1) * (4.0 + 7.0 * sin(k * PI))
					pts.append(Vector2(x, y))
					pc.append(Color(col, (0.75 if on else 0.20) * sin(k * PI) * (0.55 + 0.45 * sin(k * 14.0 - t * 5.0 + w))))
				c.draw_polyline_colors(pts, pc, 2.4 - w * 0.6, true)
		# the strands wind around the glass
		var front := []
		for i in 60:
			var k2 := i / 59.0
			for s2 in 2:
				var ang := k2 * TAU * 1.6 + t * 1.1 + s2 * PI
				var p := m + Vector2(cos(ang) * 46.0, lerpf(62.0, -62.0, k2))
				var cc := Color(cols[s2], (0.85 if on else 0.25) * (0.45 + 0.55 * (sin(ang) * 0.5 + 0.5)))
				if sin(ang) < 0.0:
					c.draw_circle(p, 2.2, cc, true, -1.0, true)
				else:
					front.append([p, cc])
		Icons.draw(c, "chamber", m, 84.0, Color.WHITE if on else Color(0.62, 0.66, 0.74))
		if grow > 0.0:
			var g := 1.0 - Game.breeding_left() / maxf(1.0, float(Game.breeding.get("total", 1.0))) if Game.is_breeding() else 1.0
			for i in 5:
				c.draw_circle(m + Vector2(0, 4), (8.0 + 20.0 * g) * (1.0 - i * 0.16) * (1.0 + 0.07 * sin(t * 3.4)), Color((cols[0] as Color).lerp(cols[1], 0.5 + 0.5 * sin(t * 1.3)), 0.16), true, -1.0, true)
		for f: Array in front:
			c.draw_circle(f[0], 2.7, f[1], true, -1.0, true))
	art_nodes.append(c)
	lab_box.add_child(c)


func _on_hatched(child: Dictionary) -> void:
	main.show_hatch(child)
	_build_lists()
	_update_lab()
	lab_box.add_child(HSeparator.new())
	if child.has("copy_of"):
		lab_box.add_child(UI.label("No hybrid this time...", 20, UI.GOLD))
		lab_box.add_child(UI.label("A copy of %s hatched." % child["copy_of"], 14, UI.SOFT))
	else:
		lab_box.add_child(UI.label("A new hybrid is born!", 20, UI.GREEN))
	lab_box.add_child(_art(child, Vector2(400, 100), Art.unit_radius(child, 28.0)))
	lab_box.add_child(UI.wrap_label("%s - %s, %d elements" % [child["name"], Game.species_name(child), Game.elements(child)], 15, UI.TEXT, 400))
	lab_box.add_child(UI.strength_row(child["strengths"], 38.0))
