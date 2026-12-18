class_name GenmodLab
extends Control
## The genmod lab of one planet (opened from the planet's menu on the galaxy map). It shows only
## the animals of that planet you brought up to the ship, each with a picture of how it looks.
## Choose three (1st: body and legs, 2nd: head, 3rd: back and tail) and attempt the fusion for
## shards. Some species fuse much more easily than others. A failed attempt uses up the animals,
## but you choose a consolation: your shards back, or one of the three animals back into the lab.

var pid := ""
var picks: Array = []            # indices into the lab's list, in the order chosen
var status := ""                 # last result (text)
var status_col := UI.SOFT
var on_done: Callable            # called after a successful fusion (the new creature)
var portraits := {}              # species id -> SubViewport
var body: VBoxContainer
var tank_bar: ProgressBar        # the fusion in progress
var tank_label: Label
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
	UI.guide_button(self, "The genmod lab",
		"Pick 3 animals: the 1st gives the body, the 2nd the head, the 3rd the back. Some species fuse better than others - the chance is shown.\n\nTraits from where an animal was caught (storm, night, deep sea ...) go over to the creature. The field guide shows each planet's legend recipe: it always works.",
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
	var pl: Dictionary = Game.planet(Game.planet_index(pid))
	var head := HBoxContainer.new()
	body.add_child(head)
	var title := UI.label("Genmod lab  ·  animals of %s" % pl["name"], 24, UI.PINK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UI.label("%s shards   " % Game.shards_text(), 17, UI.CYAN))
	var close := UI.button("Close", UI.CYAN, Vector2(100, 38), 15)
	close.pressed.connect(queue_free)
	head.add_child(close)
	tank_bar = null
	tank_label = null
	_tank()
	var pool := _pool()
	if pool.is_empty():
		body.add_child(UI.wrap_label("No animals of %s on board. Land there, carry animals to your capsule (E) and fly up to the ship - they come into this lab." % pl["name"], 16, UI.SOFT, 1040))
		return
	body.add_child(UI.wrap_label("Choose 3 animals: the 1st gives the body and legs, the 2nd the head, the 3rd the back and tail. The fusion makes one %s fighting creature with %s's element - if it works. Traits from where the animals were caught (storm, night ...) go over to the creature." % [pl["species"], pl["name"]], 14, UI.SOFT, 1040))
	if Game.legend_unlocked(pid):
		body.add_child(UI.wrap_label("Legend recipe unlocked: %s  ->  %s (always works, +20%% health and attack)" % [AnimalTraits.names(Game.legend_recipe(pid)), Game.legend_name(pid)], 14, UI.GOLD, 1040))
	# the animals you have, each with its picture
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1060, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for i in pool.size():
		grid.add_child(_card(i, str(pool[i])))
	# the chosen ones and the chance
	var names := _names()
	var roles := ["body and legs", "head", "back and tail"]
	for k in names.size():
		var t := AnimalTraits.of(CatchTraits.species_of(str(names[k])))
		var tr := CatchTraits.trait_of(str(names[k]))
		body.add_child(UI.label("%d.  %s  ->  %s%s" % [k + 1, t["name"], roles[k], ("   ·   " + CatchTraits.label(tr)) if tr != "" else ""], 15, UI.TEXT))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	body.add_child(bottom)
	var price := Game.genmod_price(pid)
	var why := Game.can_genmod(pid, names)
	if not Game.genmod_job.is_empty():
		why = "The fusion tank is busy"
	var secs := Game.genmod_time(pid, names) if names.size() == Game.SAMPLES_PER_CREATURE else 0.0
	var go := UI.button("Start the fusion  ·  %d shards%s" % [price, ("  ·  %s" % _time(secs)) if secs > 0.0 else ""], UI.PINK, Vector2(420, 48), 16)
	go.disabled = why != ""
	go.pressed.connect(_attempt)
	bottom.add_child(go)
	var back := UI.button("Bring them back to %s" % pl["name"], UI.GREY.lightened(0.3), Vector2(320, 48), 15)
	back.disabled = names.is_empty()
	back.pressed.connect(_release)
	bottom.add_child(back)
	if names.size() == Game.SAMPLES_PER_CREATURE:
		var ch := Game.fuse_chance(names, pid)
		if Game.is_legend_recipe(pid, names):
			bottom.add_child(UI.label("Legend recipe!  100 %%  ->  %s" % Game.legend_name(pid), 18, UI.GOLD))
		else:
			bottom.add_child(UI.label("Chance: %d %%" % int(round(ch * 100.0)), 20, UI.GREEN if ch >= 0.6 else (UI.GOLD if ch >= 0.35 else UI.RED)))
	elif why != "":
		bottom.add_child(UI.label(why, 14, UI.SOFT))
	if status != "":
		body.add_child(UI.wrap_label(status, 16, status_col, 1040))


## One animal: its picture, its name, how easily it fuses; click to choose / unchoose
func _card(i: int, entry: String) -> Control:
	var sid := CatchTraits.species_of(entry)
	var tr := CatchTraits.trait_of(entry)
	var t := AnimalTraits.of(sid)
	var order := picks.find(i)
	var b := Button.new()
	b.custom_minimum_size = Vector2(165, 222)
	b.toggle_mode = true
	b.button_pressed = order >= 0
	b.focus_mode = Control.FOCUS_NONE
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(vb)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(160, 140)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = _portrait(sid)
	vb.add_child(pic)
	var nm := UI.label(("%d. " % (order + 1) if order >= 0 else "") + str(t["name"]), 13, UI.GREEN if order >= 0 else UI.TEXT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.custom_minimum_size = Vector2(160, 0)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(nm)
	var f := AnimalTraits.fusibility(sid)
	var fl := UI.label("fuses easily" if f >= 0.62 else ("fuses poorly" if f < 0.38 else "fuses fairly well"), 12, UI.GREEN if f >= 0.62 else (UI.RED if f < 0.38 else UI.GOLD))
	fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(fl)
	var tl := UI.label(CatchTraits.name_of(tr) if tr != "" else " ", 12, CatchTraits.color(tr))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tr != "":
		tl.tooltip_text = CatchTraits.label(tr)
	vb.add_child(tl)
	b.pressed.connect(func():
		if picks.has(i):
			picks.erase(i)
		elif picks.size() < Game.SAMPLES_PER_CREATURE:
			picks.append(i)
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


func _time(secs: float) -> String:
	if secs >= 3600.0:
		return "%d h %02d min" % [int(secs / 3600.0), int(fmod(secs, 3600.0) / 60.0)]
	if secs >= 60.0:
		return "%d min %02d s" % [int(secs / 60.0), int(fmod(secs, 60.0))]
	return "%d s" % int(ceil(secs))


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
		tank_label = UI.label("", 14, UI.TEXT)
		vb.add_child(tank_label)
		_tick()
		return
	shown_done = true
	if bool(j.get("ok", false)):
		var u = Game.get_unit(int(j.get("unit", 0)))
		var nm := "a new creature" if u == null else "%s, a new %s," % [u["name"], Game.species_name(u)]
		vb.add_child(UI.label("The fusion worked!  %s joined your crew." % nm, 16, UI.GREEN))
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
	vb.add_child(UI.label("The fusion failed - the animals did not survive the tank. Take one thing back:", 16, UI.ORANGE))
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
	tank_label.text = "%s left" % _time(left)


func _process(_delta: float) -> void:
	_tick()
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


# ---------------------------------------------------------------- pictures of the animals
## A small picture of the animal: the real 3D animal (as on its planet) in its own little
## 3D scene, rendered once
func _portrait(sid: String) -> Texture2D:
	if portraits.has(sid):
		return (portraits[sid] as SubViewport).get_texture()
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 224)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a0a6d0")
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key_l := DirectionalLight3D.new()
	key_l.light_energy = 1.3
	key_l.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-50), 0)
	vp.add_child(key_l)
	var a := Wildlife.new()
	# (a picture only: the animal never runs its behaviour - that needs a planet around it)
	a.process_mode = Node.PROCESS_MODE_DISABLED
	a.setup(sid, null, Vector3.UP * 10.0, 7)
	a.transform = Transform3D.IDENTITY
	vp.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	var box := CreatureStage.bounds(a)
	var ext := maxf(box.size.y, maxf(box.size.x, box.size.z))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(ext * 1.25, 0.3)
	vp.add_child(cam)
	var look := box.get_center()
	cam.position = look + Vector3(1.0, 0.45, 0.75).normalized() * (ext * 3.0 + 2.0)
	cam.look_at(look, Vector3.UP)
	portraits[sid] = vp
	# (rendered for a moment, then the picture stays as it is)
	get_tree().create_timer(0.5).timeout.connect(func():
		if is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	return vp.get_texture()
