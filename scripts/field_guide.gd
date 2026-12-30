class_name FieldGuide
extends Control
## The field guide of one planet: a page for every animal species. Observing an animal (E on the
## planet) fills its page. The legend recipe at the top: three animals of the planet that always
## fuse into a legend creature - it works once you have discovered half of the planet's animals,
## those three included. Opened from the galaxy map (planet menu) and on the planet (8 or H).

var pid := ""
var photo: AnimalPhoto           # the animals' pictures
var body: VBoxContainer


static func open(parent: Node, planet_id: String) -> FieldGuide:
	var g := FieldGuide.new()
	g.pid = planet_id
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(g)
	return g


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	photo = AnimalPhoto.new()
	add_child(photo)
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
		"Every animal of a planet has a page. Scan animals (2) on the planet to fill them.\n\nHalf of the pages - including the three gold ones - unlock the legend recipe: a fusion that always works and makes a stronger, named creature.",
		UI.GREEN, Vector2(966, 50), Vector2(836, 92), 340.0)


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
	body.add_child(UI.wrap_label("Look at an animal and scan it (2): its page fills in. Every page brings you closer to the planet's legend recipe.", 14, UI.SOFT, 1060))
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
		vb.add_child(UI.wrap_label("UNLOCKED: catch these three animals and fuse them (capsule or Fusion lab) - it always works and makes the %s (+20%% health and attack)." % Game.legend_name(pid), 14, UI.GREEN, 1040))
	else:
		vb.add_child(UI.wrap_label("Discover %d of the %d animals (now %d), these three included, and the recipe works: the fusion always succeeds and makes a legend creature (+20%% health and attack)." % [need, prog[1], prog[0]], 14, UI.SOFT, 1040))
		var bar := ProgressBar.new()
		bar.max_value = float(need)
		bar.value = minf(float(prog[0]), float(need))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(1040, 12)
		UI.bar_styles(bar, UI.GOLD)
		vb.add_child(bar)


## One page: picture and name (discovered) or a question mark
func _page(id: String, in_recipe: bool) -> Control:
	var found := Game.species_found(pid, id)
	var sp := Biomes.species(id)
	var card := PanelContainer.new()
	UI.paper(card, func() -> Array: return [3 if not found else (1 if in_recipe else 0), UI.INK_RED if in_recipe else UI.INK_SOFT], 7.0)
	card.custom_minimum_size = Vector2(144, 168)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)
	if found:
		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(130, 106)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		photo.into(pic, id)
		vb.add_child(pic)
		var nm := UI.label(str(sp["name"]), 13, UI.INK)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.custom_minimum_size = Vector2(130, 0)
		vb.add_child(nm)
		card.tooltip_text = "%s\n\n%s" % [sp["name"], sp.get("desc", "")]
	else:
		var q := UI.label("?", 54, UI.GREY.lightened(0.3))
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.custom_minimum_size = Vector2(130, 106)
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vb.add_child(q)
		vb.add_child(UI.label("Not discovered", 12, UI.SOFT))
	if in_recipe:
		var r := UI.label("legend recipe", 11, UI.INK_RED)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(r)
	return card
