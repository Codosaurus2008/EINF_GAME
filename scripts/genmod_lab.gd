class_name GenmodLab
extends Control
## The fusion lab: three animals of a planet always become that planet's own creature. (Dec 25)
## There is nothing to choose about its body any more. What counts is how well the animals fuse: the
## rarer and the harder to catch, the better (Nature.rank); and where they were caught gives the
## creature its traits. A failed attempt uses up the animals, but you choose a consolation: your
## shards back, or one of the three animals; and the next attempt is a little more likely to work.

var pid := ""
var picks: Array = []            # indices into the lab's list, in the order chosen
var status := ""                 # last result (text)
var status_col := UI.SOFT
var on_done: Callable            # called after a successful fusion (the new creature)
var photo: AnimalPhoto           # the animals' pictures
var body: VBoxContainer
var tank_bar: ProgressBar        # the fusion in progress
var tank_label: Label
var hurry_b: Button = null       # finish it now, for shards
var shown_done := false          # (the panel is rebuilt once when the fusion is over)


static func open(parent: Control, planet_id: String, done: Callable = Callable()) -> GenmodLab:
	var lab := GenmodLab.new()
	lab.pid = planet_id
	lab.on_done = done
	lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(lab)
	return lab


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var before := Snd.playing()
	Snd.music("lab", 1.6)
	tree_exited.connect(func() -> void:
		if Snd.playing() == "lab":
			Snd.music(before if before != "lab" else "orbit", 1.6))
	photo = AnimalPhoto.new()
	add_child(photo)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := UI.panel(UI.PINK)
	p.position = Vector2(90, 40)
	p.custom_minimum_size = Vector2(1100, 640)
	add_child(p)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	p.add_child(body)
	_refresh()
	UI.guide_button(self, "The fusion lab",
		"Any 3 animals of a planet become that planet's own creature - if it works. The rarer an animal is and the harder it is to catch, the better it fuses. Every failure makes the next try a little better.\n\nWhere an animal was caught (in a storm, at night, in the deep sea ...) gives the creature a trait. The field guide shows each planet's legend recipe: it always works.",
		UI.PINK, Vector2(1080, 676), Vector2(860, 450), 360.0)


func _pool() -> Array:
	return Game.samples_of(pid)


func _names() -> Array:
	var pool := _pool()
	var out: Array = []
	for i: int in picks:
		if i < pool.size():
			out.append(str(pool[i]))
	return out


func _refresh() -> void:
	for c in body.get_children():
		c.queue_free()
	var n := Game.planet_index(pid)
	var pl: Dictionary = Game.planet(n)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	body.add_child(head)
	for d: int in [-1, 1]:
		var sw := UI.button("‹" if d < 0 else "›", UI.CYAN, Vector2(38, 36), 20)
		var to := _next_planet(n, d)
		sw.disabled = to < 0
		sw.pressed.connect(func() -> void:
			pid = str(Game.planet(to)["id"])
			picks.clear()
			status = ""
			_refresh())
		head.add_child(sw)
	var title := UI.label("Fusion lab  ·  %s" % pl["name"], 24, UI.PINK)
	head.add_child(title)
	var sub := UI.caption("3 animals = 1 %s" % CreatureSpecies.name_of(pid), UI.SOFT)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sub)
	head.add_child(UI.label("%s shards   " % Game.shards_text(), 17, UI.SHARD))
	var close := UI.button("Close", UI.CYAN, Vector2(100, 38), 15)
	close.pressed.connect(queue_free)
	head.add_child(close)
	tank_bar = null
	tank_label = null
	_tank()
	var pool := _pool()
	if pool.is_empty():
		body.add_child(UI.wrap_label("No animals of %s on board. Land there and catch some with bio-orbs (1) - when you fly up they come into this lab." % pl["name"], 16, UI.SOFT, 1040))
		return
	_bench(pl)
	if Game.legend_unlocked(pid):
		body.add_child(UI.label("Legend recipe:  %s  =  %s" % [AnimalTraits.names(Game.legend_recipe(pid)), Game.legend_name(pid)], 15, UI.GOLD))
	# the animals you have: one card for each kind, the best ones first
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1068, 222)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var kinds := {}
	for i in pool.size():
		var e := str(pool[i])
		if not kinds.has(e):
			kinds[e] = []
		(kinds[e] as Array).append(i)
	var order: Array = kinds.keys()
	order.sort_custom(func(x: String, y: String) -> bool: return AnimalTraits.fusibility(CatchTraits.species_of(x)) > AnimalTraits.fusibility(CatchTraits.species_of(y)))
	for e2: String in order:
		grid.add_child(_card(e2, kinds[e2]))
	var names := _names()
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	body.add_child(bottom)
	var price := Game.genmod_price(pid)
	var why := Game.can_genmod(pid, names)
	if not Game.genmod_job.is_empty():
		why = "The fusion tank is busy"
	var secs := Game.genmod_time(pid, names) if names.size() == Game.SAMPLES_PER_CREATURE else 0.0
	var go := UI.primary("Start the fusion  ·  %d shards%s" % [price, ("  ·  %s" % Game.time_text(secs)) if secs > 0.0 else ""], UI.GOLD, Vector2(420, 48), 16)
	go.disabled = why != ""
	go.pressed.connect(_attempt)
	bottom.add_child(go)
	var top := UI.button("Take the best three", UI.GREEN, Vector2(200, 48), 15)
	top.disabled = pool.size() < Game.SAMPLES_PER_CREATURE
	top.pressed.connect(_best)
	bottom.add_child(top)
	var back := UI.button("Bring them back to %s" % pl["name"], UI.GREY.lightened(0.3), Vector2(290, 48), 15)
	back.disabled = names.is_empty()
	back.pressed.connect(_release)
	bottom.add_child(back)
	if why != "" and names.size() == Game.SAMPLES_PER_CREATURE:
		bottom.add_child(UI.label(why, 15, UI.ORANGE))
	if status != "":
		body.add_child(UI.wrap_label(status, 16, status_col, 1040))


## The next freed planet (in this direction) with animals in the lab, -1 = none
func _next_planet(n: int, d: int) -> int:
	var k := n + d
	while k >= 0 and k <= mini(Game.conquered, Game.SUN - 1):
		if Game.sample_count(str(Game.planet(k)["id"])) > 0:
			return k
		k += d
	return -1


## The three animals that fuse best
func _best() -> void:
	var pool := _pool()
	var l: Array = range(pool.size())
	l.sort_custom(func(x: int, y: int) -> bool: return AnimalTraits.fusibility(CatchTraits.species_of(str(pool[x]))) > AnimalTraits.fusibility(CatchTraits.species_of(str(pool[y]))))
	picks = l.slice(0, Game.SAMPLES_PER_CREATURE)
	status = ""
	_refresh()


static func _fuse_ink(f: float) -> Color:
	return UI.INK_GREEN if f >= 0.62 else (UI.INK_RED if f < 0.38 else UI.INK_GOLD)


## The bench: three tubes whose light runs into the fusion chamber, where the planet's creature
## takes shape - always the same one; the ring shows how likely it is to live
func _bench(pl: Dictionary) -> void:
	var names := _names()
	var col := Color(pl["accent"]).lerp(Color.WHITE, 0.2)
	var bench := Control.new()
	bench.custom_minimum_size = Vector2(1068, 212)
	body.add_child(bench)
	preview_node = bench
	var full := names.size() == Game.SAMPLES_PER_CREATURE
	var pu: Dictionary = Game.preview_unit(pid, names if not names.is_empty() else [])
	var legend := full and Game.is_legend_recipe(pid, names)
	var ch := 1.0 if legend else (Game.fuse_chance(names, pid) if full else 0.0)
	for k in 3:
		var has := k < names.size()
		var box := PanelContainer.new()
		box.position = Vector2(k * 212.0, 0)
		box.size = Vector2(196, 208)
		box.custom_minimum_size = Vector2(196, 208)
		if has:
			UI.paper(box, func() -> Array: return [1, UI.INK_RED], 12.0)
		else:
			var cs := UI.card()
			cs.set_content_margin_all(12)
			cs.bg_color = Color(0.93, 0.88, 0.78, 0.03)
			box.add_theme_stylebox_override("panel", cs)
		bench.add_child(box)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		box.add_child(vb)
		vb.add_child(UI.caption("Tube %d" % (k + 1), UI.INK_RED if has else UI.SOFT))
		if has:
			var sid := CatchTraits.species_of(str(names[k]))
			var f := AnimalTraits.fusibility(sid)
			var pic := TextureRect.new()
			pic.custom_minimum_size = Vector2(172, 108)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			photo.into(pic, sid)
			vb.add_child(pic)
			var nm := UI.label(str(AnimalTraits.of(sid)["name"]), 15, UI.INK)
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vb.add_child(nm)
			var fl := UI.label("fuses %d %%" % int(round(f * 100.0)), 14, _fuse_ink(f))
			fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vb.add_child(fl)
		else:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 58)
			vb.add_child(gap)
			var w := UI.wrap_label("Put an animal in: click one below", 14, UI.SOFT, 170)
			w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vb.add_child(w)
	bench.draw.connect(func() -> void:
		var tm := Time.get_ticks_msec() / 1000.0
		var m := Vector2(800, 104)
		for i in 9:
			bench.draw_circle(m, 118.0 - i * 11.0, Color(col, (0.012 + 0.012 * names.size()) * (0.85 + 0.15 * sin(tm * 2.0))))
		# the light of the three tubes
		for k in 3:
			var on := k < names.size()
			var pts := PackedVector2Array()
			var pc := PackedColorArray()
			var from := Vector2(630.0, 40.0 + k * 62.0)
			for i in 36:
				var q := i / 35.0
				pts.append(from.lerp(m + Vector2(-46, (k - 1) * 26.0), q) + Vector2(0, sin(q * 8.0 - tm * 3.0 + k * 2.0) * 7.0 * sin(q * PI)))
				pc.append(Color(UI.PINK if on else Color(0.60, 0.56, 0.48), (0.85 if on else 0.18) * (0.45 + 0.55 * sin(q * 12.0 - tm * 6.0))))
			bench.draw_polyline_colors(pts, pc, 2.6, true)
		Icons.draw(bench, "chamber_empty", m, 106.0)
		var a := 0.30 + 0.70 * names.size() / float(Game.SAMPLES_PER_CREATURE)
		bench.draw_set_transform(Vector2(0, sin(tm * 1.6) * 3.0), 0.0, Vector2.ONE)
		CreatureSprites.draw(bench, pu, m + Vector2(0, 14), 30.0, a, "")
		bench.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 6:
			bench.draw_circle(m + Vector2(sin(tm * 0.9 + i * 1.7) * 38.0, 56.0 - fposmod(tm * 22.0 + i * 21.0, 118.0)), 1.6 + (i % 3) * 0.7, Color(1, 1, 1, 0.5 * a), true, -1.0, true)
		# the chance as a ring
		if full:
			var cc := UI.GOLD if legend or (ch >= 0.35 and ch < 0.6) else (UI.GREEN if ch >= 0.6 else UI.RED)
			var rm := Vector2(990, 76)
			bench.draw_arc(rm, 50.0, 0, TAU, 72, Color(1, 1, 1, 0.10), 9.0, true)
			bench.draw_arc(rm, 50.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(ch, 0.01), 72, cc, 9.0, true)
			bench.draw_string(UI.head_font(), rm + Vector2(-50, 11), "%d %%" % int(round(ch * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, 100, 28, UI.TEXT)
			bench.draw_string(UI.font(), rm + Vector2(-78, 78), Game.legend_name(pid) if legend else "chance that it works", HORIZONTAL_ALIGNMENT_CENTER, 156, 14, UI.GOLD if legend else UI.SOFT)
			if Game.fuse_luck > 0.0 and not legend:
				bench.draw_string(UI.font(), rm + Vector2(-88, 98), "+%d %% learned from failures" % int(round(Game.fuse_luck * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, 176, 13, UI.GREEN)
			if Radio.bonus() > 0.0 and not legend:
				bench.draw_string(UI.font(), rm + Vector2(-88, 118 if Game.fuse_luck > 0.0 else 98), Radio.bonus_text(), HORIZONTAL_ALIGNMENT_CENTER, 176, 13, UI.ORANGE)
		else:
			bench.draw_string(UI.font(), Vector2(912, 108), "%d of 3 animals" % names.size(), HORIZONTAL_ALIGNMENT_CENTER, 156, 16, UI.SOFT))


## One kind of animal: its picture, how many you have, how well it fuses; click to put one in a
## tube, click again when all you have of it are in to take them out
func _card(entry: String, who: Array) -> Control:
	var sid := CatchTraits.species_of(entry)
	var tr := CatchTraits.trait_of(entry)
	var inside := who.filter(func(i: int) -> bool: return picks.has(i)).size()
	var b := Button.new()
	b.custom_minimum_size = Vector2(143, 186)
	b.focus_mode = Control.FOCUS_NONE
	UI.paper(b, func() -> Array: return [1 if inside > 0 else (2 if b.is_hovered() else 0), UI.INK_RED if inside > 0 else UI.INK_SOFT])
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(vb)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(139, 106)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.into(pic, sid)
	vb.add_child(pic)
	var f := AnimalTraits.fusibility(sid)
	for l: Array in [[str(AnimalTraits.of(sid)["name"]), 13, UI.INK_RED if inside > 0 else UI.INK],
			["fuses %d %%" % int(round(f * 100.0)), 13, _fuse_ink(f)], [CatchTraits.name_of(tr) if tr != "" else " ", 12, UI.INK_SOFT]]:
		var lb := UI.label(str(l[0]), int(l[1]), l[2])
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.clip_text = true
		lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lb.custom_minimum_size = Vector2(139, 0)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lb)
	if tr != "":
		b.tooltip_text = CatchTraits.label(tr)
	if who.size() > 1 or inside > 0:
		var tag := UI.label("%d / %d" % [inside, who.size()] if inside > 0 else "x %d" % who.size(), 15, UI.INK_RED if inside > 0 else UI.INK)
		tag.position = Vector2(10, 5)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tag)
	b.pressed.connect(func() -> void:
		var free := who.filter(func(i: int) -> bool: return not picks.has(i))
		if free.is_empty() or picks.size() >= Game.SAMPLES_PER_CREATURE:
			picks = picks.filter(func(i: int) -> bool: return not who.has(i))
		else:
			picks.append(free[0])
		status = ""
		_refresh())
	return b


## Starts the fusion: the animals go into the tank; the result comes when the time is over
func _attempt() -> void:
	var why := Game.start_genmod(pid, _names())
	if why != "":
		status = why
		status_col = UI.ORANGE
	else:
		status = ""
		picks.clear()
		shown_done = false
	_refresh()


## The fusion tank: what is fusing and how long it still takes - or the result
func _tank() -> void:
	var j: Dictionary = Game.genmod_job
	if j.is_empty():
		return
	var box := UI.panel(UI.PINK)
	body.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	box.add_child(vb)
	var what := AnimalTraits.names(CatchTraits.species_list(j["picks"]))
	var where: String = Game.planet(Game.planet_index(str(j["pid"])))["name"]
	if not bool(j.get("done", false)):
		vb.add_child(UI.label("Fusing (%s):  %s   ·   chance %d %%" % [where, what, int(round(float(j["chance"]) * 100.0))], 15, UI.PINK))
		tank_bar = ProgressBar.new()
		tank_bar.custom_minimum_size = Vector2(1000, 18)
		tank_bar.show_percentage = false
		tank_bar.max_value = float(j["total"])
		vb.add_child(tank_bar)
		var row := HBoxContainer.new()
		vb.add_child(row)
		tank_label = UI.label("", 14, UI.TEXT)
		tank_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tank_label)
		hurry_b = UI.button("", UI.SHARD, Vector2(230, 32), 14)
		hurry_b.pressed.connect(func() -> void: Game.hurry_fusion())
		row.add_child(hurry_b)
		_tick()
		return
	shown_done = true
	if bool(j.get("ok", false)):
		var u = Game.get_unit(int(j.get("unit", 0)))
		var nm := "a new creature" if u == null else "%s, a new %s," % [u["name"], Game.species_name(u)]
		vb.add_child(UI.label("The fusion worked!  %s is sealed in its pod - crack it open on the ship." % nm, 16, UI.GREEN))
		if u != null and u.get("legend", false):
			vb.add_child(UI.label("A legend of %s: +20%% health and attack." % where, 15, UI.GOLD))
		if u != null and not (u.get("traits", []) as Array).is_empty():
			var tl: Array = []
			for tr in u["traits"]:
				tl.append(CatchTraits.label(str(tr)))
			vb.add_child(UI.label("Traits:  " + ",   ".join(tl), 14, UI.CYAN))
	elif Game.needs_consolation():
		_consolation(vb, j)
		return
	else:
		vb.add_child(UI.label("The fusion failed - the animals are back in the lab (%s)." % what, 16, UI.ORANGE))
	var ok := UI.button("OK", UI.PINK, Vector2(120, 36), 15)
	ok.pressed.connect(func():
		var was_ok := bool(Game.genmod_job.get("ok", false))
		var uid := int(Game.genmod_job.get("unit", 0))
		Game.clear_genmod()
		if was_ok and on_done.is_valid() and Game.get_unit(uid) != null:
			on_done.call(Game.get_unit(uid))
		_refresh())
	vb.add_child(ok)


## A failed fusion: choose what you get back - the shards, or one of the three animals
func _consolation(vb: VBoxContainer, j: Dictionary) -> void:
	vb.add_child(UI.label("The fusion failed. Take one thing back - and the next try is 15 % more likely to work:", 16, UI.ORANGE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	var sb := UI.button("Shards back  ·  +%d" % Game.genmod_refund(), UI.SHARD, Vector2(230, 40), 15)
	sb.pressed.connect(func():
		var n := Game.genmod_refund()
		if Game.settle_failed_genmod("shards"):
			status = "You got your %d shards back." % n
			status_col = UI.SHARD
		_refresh())
	row.add_child(sb)
	var orl := UI.label("or keep", 15, UI.SOFT)
	orl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(orl)
	var seen := {}
	for sp in j["picks"]:
		var sid := str(sp)
		if seen.has(sid):
			continue
		seen[sid] = true
		var an := str(AnimalTraits.of(CatchTraits.species_of(sid))["name"])
		var atr := CatchTraits.trait_of(sid)
		var ab := UI.button(an + ((" · " + CatchTraits.name_of(atr)) if atr != "" else ""), UI.CYAN, Vector2(190, 40), 14)
		ab.tooltip_text = "This animal comes back into the lab"
		ab.pressed.connect(func():
			if Game.settle_failed_genmod(sid):
				status = "%s is back in the lab." % an
				status_col = UI.CYAN
			_refresh())
		row.add_child(ab)


func _tick() -> void:
	if tank_bar == null or not is_instance_valid(tank_bar):
		return
	var j: Dictionary = Game.genmod_job
	if j.is_empty():
		return
	var left := Game.genmod_left()
	tank_bar.value = float(j["total"]) - left
	tank_label.text = "%s left" % Game.time_text(left)
	if hurry_b != null and is_instance_valid(hurry_b):
		hurry_b.text = "Finish now  ·  %d shards" % Game.hurry_price(left)
		hurry_b.disabled = Game.shards < Game.hurry_price(left)


var preview_node: Control = null


func _process(_delta: float) -> void:
	_tick()
	if preview_node != null and is_instance_valid(preview_node):
		preview_node.queue_redraw()
	# the fusion just finished: show the result
	if not Game.genmod_job.is_empty() and bool(Game.genmod_job.get("done", false)) and not shown_done:
		_refresh()


func _release() -> void:
	var names := _names()
	if names.is_empty():
		return
	Game.release_animals(pid, names)
	status = "%s brought back to %s." % [AnimalTraits.names(CatchTraits.species_list(names)), Game.planet(Game.planet_index(pid))["name"]]
	status_col = UI.CYAN
	picks.clear()
	_refresh()
