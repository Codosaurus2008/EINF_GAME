class_name FieldGuide
extends Control
## The field guide of one planet: a page for every animal species. Observing an animal (E on the
## planet) fills its page. The legend recipe at the top: three animals of the planet that always
## fuse into a legend creature - it works once you have discovered half of the planet's animals,
## those three included. Opened from the galaxy map (planet menu) and on the planet (L).

var pid := ""
var portraits := {}              # species id -> SubViewport
var body: VBoxContainer


static func open(parent: Node, planet_id: String) -> FieldGuide:
	var g := FieldGuide.new()
	g.pid = planet_id
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(g)
	return g


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var pl: Dictionary = Game.planet(Game.planet_index(pid))
	var p := UI.panel(Color(pl["accent"]).lerp(UI.GREEN, 0.4))
	p.position = Vector2(90, 30)
	p.custom_minimum_size = Vector2(1100, 660)
	add_child(p)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	p.add_child(body)
	_build()
	UI.guide_button(self, "The field guide",
		"Every animal of a planet has a page. Observe animals (E) on the planet to fill them.\n\nHalf of the pages - including the three gold ones - unlock the legend recipe: a fusion that always works and makes a stronger, named creature.",
		UI.GREEN, Vector2(1090, 676), Vector2(870, 480), 340.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.keycode == KEY_L):
		get_viewport().set_input_as_handled()
		queue_free()


func _build() -> void:
	var pl: Dictionary = Game.planet(Game.planet_index(pid))
	var head := HBoxContainer.new()
	body.add_child(head)
	var prog: Array = Game.guide_progress(pid)
	var title := UI.label("Field guide  ·  animals of %s   (%d / %d discovered)" % [pl["name"], prog[0], prog[1]], 24, UI.GREEN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UI.button("Close", UI.CYAN, Vector2(100, 38), 15)
	close.pressed.connect(queue_free)
	head.add_child(close)
	body.add_child(UI.wrap_label("Walk up to an animal and press E to observe it: its page fills in. Every page brings you closer to the planet's legend recipe.", 14, UI.SOFT, 1060))
	_recipe_box(pl, prog)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1070, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	var recipe := Game.legend_recipe(pid)
	for id: String in Game.guide_species(pid):
		grid.add_child(_page(id, recipe.has(id)))


## The legend recipe: which three animals, how far you are, what it makes
func _recipe_box(pl: Dictionary, prog: Array) -> void:
	var box := UI.panel(UI.GOLD)
	body.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	box.add_child(vb)
	var unlocked := Game.legend_unlocked(pid)
	vb.add_child(UI.label("Legend recipe of %s:  %s" % [pl["name"], Game.legend_name(pid)], 18, UI.GOLD))
	var names: Array = []
	for id: String in Game.legend_recipe(pid):
		names.append(str(Biomes.species(id)["name"]) if Game.species_found(pid, id) else "???  (not discovered yet)")
	vb.add_child(UI.label("  +  ".join(names), 15, UI.TEXT))
	var need := Game.guide_needed(pid)
	if unlocked:
		vb.add_child(UI.wrap_label("UNLOCKED: bring these three animals up to the ship and fuse them in the genmod lab - it always works and makes the %s (+20%% health and attack)." % Game.legend_name(pid), 14, UI.GREEN, 1040))
	else:
		vb.add_child(UI.wrap_label("Discover %d of the %d animals (now %d), these three included, and the recipe works: the fusion always succeeds and makes a legend creature (+20%% health and attack)." % [need, prog[1], prog[0]], 14, UI.SOFT, 1040))
		var bar := ProgressBar.new()
		bar.max_value = float(need)
		bar.value = minf(float(prog[0]), float(need))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(1040, 12)
		bar.add_theme_stylebox_override("background", UI.style(Color(0.1, 0.1, 0.2), UI.GREY, 6, 1))
		bar.add_theme_stylebox_override("fill", UI.style(UI.GOLD, UI.GOLD, 6, 0))
		vb.add_child(bar)


## One page: picture and name (discovered) or a question mark
func _page(id: String, in_recipe: bool) -> Control:
	var found := Game.species_found(pid, id)
	var sp := Biomes.species(id)
	var card := PanelContainer.new()
	var border := UI.GOLD if in_recipe else (UI.GREEN if found else UI.GREY)
	var sb := UI.style(Color(0.1, 0.11, 0.24, 0.95), Color(border, 0.8 if found or in_recipe else 0.5), 8, 2 if in_recipe else 1)
	sb.set_content_margin_all(4)
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(144, 168)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)
	if found:
		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(136, 110)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture = _portrait(id)
		vb.add_child(pic)
		var nm := UI.label(str(sp["name"]), 13, UI.TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.custom_minimum_size = Vector2(136, 0)
		vb.add_child(nm)
		card.tooltip_text = "%s\n\n%s" % [sp["name"], sp.get("desc", "")]
	else:
		var q := UI.label("?", 54, UI.GREY.lightened(0.3))
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.custom_minimum_size = Vector2(136, 110)
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vb.add_child(q)
		vb.add_child(UI.label("Not discovered", 12, UI.SOFT))
	if in_recipe:
		var r := UI.label("legend recipe", 11, UI.GOLD)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(r)
	return card


## The real 3D animal in a little scene, rendered once (like the genmod lab's pictures)
func _portrait(sid: String) -> Texture2D:
	if portraits.has(sid):
		return (portraits[sid] as SubViewport).get_texture()
	var vp := SubViewport.new()
	vp.size = Vector2i(220, 180)
	vp.transparent_bg = true
	vp.own_world_3d = true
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
	a.process_mode = Node.PROCESS_MODE_DISABLED
	a.setup(sid, null, Vector3.UP * 10.0, 7)
	a.transform = Transform3D.IDENTITY
	vp.add_child(a)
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
	get_tree().create_timer(0.5).timeout.connect(func():
		if is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	return vp.get_texture()
