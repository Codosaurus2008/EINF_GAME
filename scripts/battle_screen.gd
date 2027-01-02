class_name BattleScreen
extends Control
## Battle for planet `planet_n`. A battle is several combats (rounds):
## 1. Prepare (30 s): buy creatures in the shop below, buy more places, drag them onto your
##    side of the arena (below). You can already see the enemy wave at the other end.
## 2. Fight (Jan 1): in an arena with rocks, crates and tall grass. You steer one of your creatures
##    yourself, all the others think for themselves (ArenaView, ArenaSim, ArenaBrain).
## 3. Win a combat: coins (more after every win). Lose: one life is gone.
## Win WIN_ROUNDS combats before your lives run out and the planet is free.

const SPOT := 1.25                    # so near (m) a creature or a place is meant by the mouse
const SHOP_TOP := 574.0               # (about) the top of the shop, always shown at the bottom
const CARD_SIZE := Vector2(192, 100)   # every shop card has exactly this size (also "sold" ones)
const SIDE_W := 156.0                 # width of the coins / seats / lock column of the shop

var main
var planet_n := 1
## (Dec 30) a friendly fight: {} = against the Umbra as always; {"mode": "fight", "code", "name", "army": [[creature, cell] ...]}
## against the team of a friend, {"mode": "station"} = choose the team you leave behind for your friends.
## One combat, no coins: any five of your creatures against theirs, and the weaker team is lifted until both are
## equally strong - so what decides is who stands where, not who has played longer
var duel := {}
var page := 0
var stars: Array
var t := 0.0

# battle state
var phase := "prep"            # prep, fight, result, over
var wins := 0
var losses := 0
var coins: int = Game.start_coins()
var places: int = Game.START_PLACES
var round_no := 1
var locked := false
var timer: float = Game.PREP_TIME
var result_t := 0.0
var owned: Array = []          # creatures bought in this battle
var board: Dictionary = {}     # unit id -> Vector2i cell
var bench: Array = []          # BENCH_SIZE slots: unit Dictionary or null
var shop: Array = []           # SHOP_SIZE slots: unit Dictionary or null (bought)
var wave: Array = []           # [unit, Vector2i cell] pairs
var sim: ArenaSim = null
var arena: ArenaView = null
var stage: ArenaStage = null     # the arena of this combat, built while you prepare
var plan := 0                    # which one it is
var fade: ColorRect = null
var replay := false              # this planet is free already: fought for the fight, nothing can be lost
var lead := -999                 # the creature you steer (unit id)
var rotated := 0
var merc_id := -1
# the 3D presentation: real creatures on the 3D field (BattleActors), 3D effects (BattleFX)
var actors: BattleActors = null
var bfx: BattleFX = null
var shown3d := {}               # unit id -> drawn as a 3D model this frame

# dragging
var drag_u: Variant = null
var drag_from := Vector2.ZERO
var hover_u: Variant = null
var info_pop: Control = null   # right-click window with the strengths

# interface
var round_l: Label
var timer_l: Label
var coins_l: Label
var places_l: Label
var place_b: Button
var fight_b: Button
var lock_b: Button
var rot_b: Button
var panels: Array = []           # everything that belongs to the board and not to the fight
var wave_l: Label
var detail: VBoxContainer
var foe_box: VBoxContainer       # right: their veils and the arena of this combat
var banner_l: Label
var sign_t := 0.0
var banner_c := Color.WHITE       # paint of the sign
var shop_box: HBoxContainer
var over_box: VBoxContainer
var menu_box: PanelContainer
var shop_panel: PanelContainer
var top_layer: Control
var field: Dictionary = {}       # weather and time of day of this combat (BattleField.roll)
var field_rng := RandomNumberGenerator.new()
var side_box: VBoxContainer      # left: team bonuses and the battlefield forecast
var weather_fx: Node3D = null    # rain / snow / embers over the board, the light of the time of day
var env3: Environment
var sky3: ProceduralSkyMaterial
var sun3: DirectionalLight3D
var base_look := {}


func _ready() -> void:
	replay = duel.is_empty() and planet_n <= Game.conquered
	mouse_filter = Control.MOUSE_FILTER_STOP
	stars = Art.make_stars(200, Vector2(1280, 720), 11)
	field_rng.randomize()
	for i in Game.BENCH_SIZE:
		bench.append(null)
	_build_3d()
	_build_panel()
	_build_shop()
	# (the dragged creature is drawn above every panel, also over the shop when you sell it)
	top_layer = Control.new()
	top_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_layer.draw.connect(_draw_top)
	add_child(top_layer)
	if _friendly():
		places = Radio.TEAM
		_last_team()
	_roll_shop()
	_new_wave()
	_refresh()
	_first_guides()
	panels.append_array([shop_panel, guide_b])


# ================================================================== panels
func _build_panel() -> void:
	var pl: Dictionary = Game.PLANETS[planet_n]
	# top left, small: the battle, the round, the timer, fight / speed / menu
	var lp := UI.panel(UI.GOLD)
	lp.position = Vector2(12, 12)
	lp.custom_minimum_size = Vector2(300, 0)
	add_child(lp)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	lp.add_child(left)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	left.add_child(trow)
	var tl := UI.label("Battle for %s" % pl["name"] if not _friendly() else {"fight": "Friendly fight", "station": "Your team for friends", "practice": "Training ground"}[str(duel["mode"])], 18, Color(pl["accent"]).lerp(UI.TEXT, 0.4))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(tl)
	trow.add_child(UI.info_button("Training", TRAINING, UI.GOLD) if _training() else UI.info_button("A friendly fight", FRIENDLY_INFO, UI.GOLD) if _friendly() else UI.info_button("How a battle works", HOW % [Game.WIN_ROUNDS, Game.LIVES, pl["name"], int(Game.PREP_TIME)], Color(pl["accent"]).lerp(UI.GOLD, 0.5)))
	round_l = UI.wrap_label("", 13, UI.TEXT, 280)
	left.add_child(round_l)
	timer_l = UI.label("", 20, UI.CYAN)
	left.add_child(timer_l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	left.add_child(row)
	fight_b = UI.button("Fight now!" if not _stationing() else "Leave them here", UI.GOLD, Vector2(130 if not _stationing() else 206, 38), 16)
	fight_b.pressed.connect(_start_fight)
	row.add_child(fight_b)
	var arm_b := UI.button("Armour", UI.CYAN, Vector2(78, 38), 13)
	arm_b.visible = not _friendly()
	arm_b.pressed.connect(func() -> void:
		if phase == "prep":
			timer = maxf(timer, 20.0)
			Armoury.open(self, _unit_by_id(_lead_id())).tree_exited.connect(func() -> void:
				if is_inside_tree():
					_refresh()))
	row.add_child(arm_b)
	var menu_b := UI.button("Menu", UI.GREY.lightened(0.4), Vector2(70, 38), 13)
	menu_b.pressed.connect(_toggle_menu)
	row.add_child(menu_b)
	over_box = VBoxContainer.new()
	over_box.add_theme_constant_override("separation", 6)
	left.add_child(over_box)
	# the menu: opens under the panel when clicked
	menu_box = UI.panel(UI.GREY.lightened(0.3))
	menu_box.position = Vector2(12, 170)
	menu_box.visible = false
	add_child(menu_box)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	menu_box.add_child(mv)
	var sym := UI.button("Symbols", UI.ORANGE, Vector2(260, 36), 14)
	sym.pressed.connect(func(): main.show_legend())
	mv.add_child(sym)
	var quit := UI.button("Give up" if not _friendly() else "Back to the map" if _training() else "Back to your friends", UI.RED.lerp(UI.GREY, 0.4), Vector2(260, 36), 14)
	quit.pressed.connect(func(): main.show_map() if not _friendly() or _training() else main.show_friends())
	mv.add_child(quit)
	# messages (round won / lost ...): top centre
	# (Dec 22) at the very top, between the panels: lower down it lay on the army names
	# (Dec 24) an enamel sign with cream letters, only there while it has something to say
	banner_l = UI.wrap_label("", 19, Color("#f3ead6"), 440)
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_l.position = Vector2(420, 10)
	banner_l.add_theme_font_override("font", UI.head_font())
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 20.0
	pad.content_margin_right = 20.0
	pad.content_margin_top = 7.0
	pad.content_margin_bottom = 8.0
	banner_l.add_theme_stylebox_override("normal", pad)
	Retro.back(banner_l, func() -> Array: return [] if banner_l.text == "" else [Retro.ENAMELLED, 0, banner_c])
	add_child(banner_l)

	# top right, small: the enemy wave; the creature under the mouse appears below it
	var rp := UI.panel(UI.RED.lightened(0.2))
	rp.custom_minimum_size = Vector2(250, 0)
	add_child(rp)
	rp.visible = not _stationing()
	UI.pin_top_right(rp, 12.0, 62.0)        # (Dec 23: under the buttons - it grows when you point at a creature)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 3)
	rp.add_child(right)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 8)
	right.add_child(wrow)
	wave_l = UI.label("", 15, UI.RED.lightened(0.3))
	wave_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(wave_l)
	wrow.add_child(UI.info_button("The training team", TRAINING, UI.RED) if _training() else UI.info_button("A friend's team", FRIENDLY_INFO, UI.RED) if _friendly() else UI.info_button("The Umbra", "The Umbra of this combat wait at the other end of the arena. They are as strong as the best creatures one can have here: the more elements they wear, the stronger.\n\nPoint at a creature (yours or theirs) to see its elements, health and attack. Right-click it for its strengths.", UI.RED.lightened(0.2)))
	foe_box = VBoxContainer.new()
	foe_box.add_theme_constant_override("separation", 3)
	right.add_child(foe_box)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation", 2)
	right.add_child(detail)

	_show_detail(null)

	# left, under the battle panel: your team bonuses and the battlefield of this combat
	var sp := UI.panel(UI.CYAN.lerp(UI.GREY, 0.3))
	sp.position = Vector2(12, 192)
	sp.custom_minimum_size = Vector2(300, 0)
	sp.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(sp)
	side_box = VBoxContainer.new()
	side_box.add_theme_constant_override("separation", 2)
	sp.add_child(side_box)
	panels = [lp, rp, sp, banner_l]
	lp.resized.connect(func() -> void: sp.position.y = lp.position.y + lp.size.y + 8.0)


## The left panel: team bonuses (from the creatures on the board) and the forecast
func _update_side() -> void:
	if side_box == null:
		return
	for c in side_box.get_children():
		side_box.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	side_box.add_child(head)
	var hl := UI.label("Team bonuses", 15, UI.CYAN)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	head.add_child(UI.info_button("Team bonuses", "Take 2 creatures of the same element into the arena and all of them get that element's bonus; with 4 it is twice as strong. A hybrid counts for each of its elements.\n\nOnly creatures in the arena count, not the reserve." , UI.CYAN))
	var units: Array = []
	for id in board:
		var u: Variant = _unit_by_id(id)
		if u != null:
			units.append(u)
	var syn := BattleField.synergies(units)
	if syn.is_empty():
		side_box.add_child(UI.label("No creatures placed yet", 12, UI.SOFT))
	var almost: Array = []
	for sy: Dictionary in syn:
		var el := str(sy["el"])
		var pl: Dictionary = Game.planet(Game.planet_index(el))
		var c := int(sy["count"])
		var tier := int(sy["tier"])
		# (Dec 23) one line for every bonus that works; the ones that still need a creature share a line -
		# the list used to grow down into the shop
		if tier <= 0:
			almost.append(str(pl["name"]))
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		side_box.add_child(row)
		var col := Color(pl["color"]).lerp(UI.TEXT, 0.35)
		row.add_child(UI.label("●".repeat(mini(c, 4)), 11, col))
		var l := UI.label("%s: %s" % [pl["name"], sy["desc"]], 12, col)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.tooltip_text = "%s (%d placed): %s" % [sy["name"], c, sy["desc"]]
		row.add_child(l)
	if not almost.is_empty():
		side_box.add_child(UI.wrap_label("One more of these for a bonus: " + ", ".join(almost), 12, UI.SOFT, 280))
	for c2 in foe_box.get_children():
		foe_box.remove_child(c2)
		c2.queue_free()
	_side_veils(units)
	_side_map()
	(foe_box.get_parent().get_parent() as Control).reset_size.call_deferred()
	side_box.add_child(HSeparator.new())
	var fh := HBoxContainer.new()
	side_box.add_child(fh)
	var fl := UI.label("Battlefield", 15, UI.GOLD)
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fh.add_child(fl)
	fh.add_child(UI.info_button("The battlefield", "Every combat is fought in the planet's weather and at a time of day - shown here while you prepare. Some elements are stronger in it, some weaker. That counts for the Umbra too: they fight with this planet's element.\n\nThe Umbra are a bit stronger at night. The weather can change from one combat to the next.", UI.GOLD))
	var lines: Array = BattleField.describe(field)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 1)
	for li in lines.size():
		if li == 0:
			side_box.add_child(UI.wrap_label(str(lines[0][0]), 12, lines[0][1], 280))
			side_box.add_child(grid)
			continue
		if str(lines[li][0]).length() > 34:
			# (a whole sentence gets its own lines: in the table it made the panel as wide as the board)
			side_box.add_child(UI.wrap_label(str(lines[li][0]), 12, lines[li][1], 280))
			continue
		var gl := UI.label(str(lines[li][0]), 12, lines[li][1])
		gl.custom_minimum_size = Vector2(135, 0)
		grid.add_child(gl)


## Which elements tear the veils of this combat, and how many of your creatures on the board can
func _side_veils(units: Array) -> void:
	var need := Game.wave_veils(planet_n, wins + 1) if not _friendly() else []
	if need.is_empty():
		return
	var h := HBoxContainer.new()
	foe_box.add_child(h)
	var l := UI.label("Their veils", 15, UI.RED.lightened(0.35))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(UI.info_button("The veils", VEILS, UI.RED.lightened(0.2)))
	for e: String in need:
		var n := units.filter(func(u: Dictionary) -> bool: return (u["species"] as Array).has(e)).size()
		var pl: Dictionary = Game.planet(Game.planet_index(e))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		foe_box.add_child(row)
		row.add_child(UI.strength_icon(str(pl["strength"]), 20.0))
		var own := Game.units.filter(func(u: Dictionary) -> bool: return (u["species"] as Array).has(e)).size()
		row.add_child(UI.label("torn by %s: %s" % [pl["name"], "%d of yours" % n if n > 0 else "nobody placed yet" if own > 0 else "you have nobody!"], 13, UI.GREEN if n > 0 else UI.ORANGE if own > 0 else UI.RED))


## Who waits for you there (left), and the arena of this combat seen from above (right)
func _side_map() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	foe_box.add_child(row)
	var foes := Control.new()
	foes.custom_minimum_size = Vector2(118, 138)
	foes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(foes)
	var l := wave.duplicate()
	foes.draw.connect(func() -> void:
		for i in l.size():
			var u: Dictionary = l[i][0]
			var two := l.size() > 3
			var c := Vector2((28.0 + (i % 2) * 58.0) if two else 56.0, 24.0 + (i / 2 if two else i) * 46.0)
			var ring := BattleFX.col(str(u["veil"])) if str(u.get("veil", "")) != "" else Color(UI.RED, 0.7)
			foes.draw_circle(c, 20.0, Color(0.50, 0.36, 0.33, 0.95), true, -1.0, true)
			CreatureSprites.draw(foes, u, c + Vector2(0, 3), 15.0, -1.0, "")
			foes.draw_arc(c, 20.0, 0, TAU, 36, ring, 2.0, true)
			var n := Game.elements(u)
			for k in n:
				var q := c + Vector2((k - (n - 1) * 0.5) * 8.0, 20.0)
				foes.draw_circle(q, 4.2, Color(0.05, 0.04, 0.04), true, -1.0, true)
				foes.draw_circle(q, 3.2, BattleFX.col(str(u["species"][k])), true, -1.0, true))
	foes.create_tween().set_loops().tween_callback(foes.queue_redraw).set_delay(0.15)
	var c := Control.new()
	var k := 7.0
	c.custom_minimum_size = Vector2(ArenaMap.W * k, ArenaMap.H * k + 4.0)
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.tooltip_text = "The arena from above: rocks (grey), crates (brown), tall grass (green), %s (blue). You come from below." % str(ArenaMap.POOLS.get(str(Game.PLANETS[planet_n]["id"]), "water"))
	var m := ArenaMap.new()
	m.setup(plan)
	c.draw.connect(func() -> void:
		var half := ArenaMap.ZONE * k
		c.draw_rect(Rect2(0, 2, ArenaMap.W * k, ArenaMap.H * k), Color(0.86, 0.80, 0.66, 0.16))
		c.draw_rect(Rect2(0, 2, ArenaMap.W * k, half), Color(UI.RED, 0.28))
		c.draw_rect(Rect2(0, 2 + ArenaMap.H * k - half, ArenaMap.W * k, half), Color(UI.CYAN, 0.30))
		for y in ArenaMap.H:
			for x in ArenaMap.W:
				var col := Color.TRANSPARENT
				match m.at(Vector2i(x, y)):
					ArenaMap.WALL:
						col = Color("#8d8578")
					ArenaMap.COVER:
						col = Color("#a87a44")
					ArenaMap.BUSH:
						col = Color("#5f8a3c")
					ArenaMap.POOL:
						col = Color("#4f8fb4")
				if col.a > 0.0:
					c.draw_rect(Rect2(x * k + 0.5, 2 + y * k + 0.5, k - 1.0, k - 1.0), col))
	row.add_child(c)


func _toggle_menu() -> void:
	menu_box.visible = not menu_box.visible




## Small info box (right side). Right-click a creature for its strengths.
func _show_detail(u) -> void:
	for c in detail.get_children():
		detail.remove_child(c)
		c.queue_free()
	if u == null:
		return
	var st := ArenaSim.sheet(u)
	var who := str(duel.get("name", "")) if _friendly() and int(u["id"]) < 0 else "Umbra" if u["id"] < 0 and not u.get("merc", false) else ("volunteer" if u.get("merc", false) else "yours")
	var nm := UI.label("%s  ·  %s" % [u["name"], who], 14, UI.RED.lightened(0.3) if int(u["id"]) < 0 and not u.get("merc", false) else UI.TEXT)
	nm.clip_text = true
	nm.custom_minimum_size = Vector2(230, 0)
	detail.add_child(nm)
	detail.add_child(UI.label("%d element%s   HP %d   ATK %d   %.0f m" % [Game.elements(u), "" if Game.elements(u) == 1 else "s", int(st["hp"]), int(st["atk"]), st["far"]], 12, UI.GOLD))
	if str(u.get("veil", "")) != "":
		detail.add_child(UI.label("Veil: torn by %s" % Game.planet(Game.planet_index(str(u["veil"])))["name"], 12, UI.ORANGE))
	var gr := Game.gear_of(u) if int(u["id"]) >= 0 else ""
	if gr != "":
		detail.add_child(UI.label("wears %s" % ArenaSim.GEAR[gr]["name"], 12, UI.CYAN))
	detail.add_child(UI.strength_row(u["strengths"], 20.0))
	var tn: Array = []
	for tr in u.get("traits", []):
		tn.append(CatchTraits.name_of(str(tr)))
	if u.get("legend", false):
		tn.push_front("Legend")
	if not tn.is_empty():
		detail.add_child(UI.label(" · ".join(tn), 12, UI.CYAN))


## Right-click window that explains the strengths of one creature
func _show_strengths(u: Dictionary, at: Vector2) -> void:
	_close_info()
	var p := UI.panel(UI.ORANGE)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	info_pop = p
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	vb.add_child(UI.label("%s  -  %s" % [u["name"], Game.species_name(u)], 17, UI.ORANGE))
	var ne := Game.elements(u)
	vb.add_child(UI.label("%d element%s: health x%.1f, attack x%.1f" % [ne, "" if ne == 1 else "s", Game.ELEMENT_HP[ne - 1], Game.ELEMENT_ATK[ne - 1]], 13, UI.SOFT))
	for s in u["strengths"]:
		vb.add_child(UI.strength_line(s, 34.0, 300.0))
	for e in u["species"]:
		vb.add_child(UI.wrap_label("%s: %s" % [ArenaSim.POWER[str(e)]["name"], ArenaSim.POWER[str(e)]["desc"]], 12, UI.CYAN, 330.0))
	for tr in u.get("traits", []):
		vb.add_child(UI.label("Trait  %s" % CatchTraits.label(str(tr)), 13, CatchTraits.color(str(tr))))
	if u.get("legend", false):
		vb.add_child(UI.label("Legend: +20% health and attack", 13, UI.GOLD))
	p.reset_size()
	var sz := p.get_combined_minimum_size()
	p.position = Vector2(clampf(at.x + 16, 8, 1272 - sz.x), clampf(at.y - sz.y / 2, 8, 712 - sz.y))


func _close_info() -> void:
	if info_pop != null:
		info_pop.queue_free()
		info_pop = null


# ================================================================== shop
## The shop: always at the bottom of the screen, compact. Its right end holds the battle coins,
## the seats and the lock. Drop one of your creatures on it to sell it.
func _build_shop() -> void:
	var panel := UI.panel(UI.CYAN)
	add_child(panel)
	shop_panel = panel
	# (always centred along the bottom edge; every part has a fixed size, so it never jumps)
	panel.resized.connect(_place_shop)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	panel.add_child(hb)
	shop_box = HBoxContainer.new()
	shop_box.add_theme_constant_override("separation", 6)
	hb.add_child(shop_box)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	side.custom_minimum_size = Vector2(SIDE_W, 0)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(side)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 4)
	side.add_child(crow)
	crow.visible = not _friendly()
	crow.add_child(UI.icon("coin", 18.0))
	coins_l = UI.label("", 16, UI.GOLD)
	coins_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(coins_l)
	crow.add_child(UI.info_button("The shop", "Buy creatures for this battle with battle coins: your own creatures (\"yours\") and volunteers from freed planets. A creature costs one coin for every element it has; its level costs nothing.\n\nA bought creature goes to your side of the arena if a seat is free, else into the reserve (the round places above the shop). Seats: how many creatures may fight - \"+Seat\" buys one more.\n\nRotate: five other creatures for %d coin. The shop also changes after every combat; the lock keeps it as it is.\n\nSell: drag one of your creatures onto the shop - you get its price back." % Game.ROTATE_PRICE, UI.CYAN))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 4)
	side.add_child(srow)
	places_l = UI.label("", 13, UI.TEXT)
	places_l.clip_text = true
	places_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(places_l)
	place_b = UI.button("Seat", UI.GREEN, Vector2(84, 30), 12)
	place_b.clip_text = true
	place_b.pressed.connect(func() -> void: _buy_place() if not _friendly() else _next_page())
	srow.add_child(place_b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	side.add_child(row)
	rot_b = UI.button("Rotate  %d" % Game.ROTATE_PRICE, UI.GOLD, Vector2(SIDE_W - 40, 30), 12)
	rot_b.tooltip_text = "Turn the shop over: five other creatures for %d battle coin" % Game.ROTATE_PRICE
	rot_b.visible = not _friendly()
	rot_b.pressed.connect(_rotate)
	row.add_child(rot_b)
	lock_b = UI.icon_button("unlock", "Lock the shop: keep these creatures for the next round", UI.CYAN, Vector2(36, 30))
	lock_b.pressed.connect(_toggle_lock)
	lock_b.visible = not _friendly()
	row.add_child(lock_b)


## Keeps the shop centred along the bottom edge (shrinks it back to its contents first)
func _place_shop() -> void:
	if shop_panel == null:
		return
	var want := shop_panel.get_combined_minimum_size()
	if not shop_panel.size.is_equal_approx(want):
		shop_panel.set_deferred("size", want)
	shop_panel.position = Vector2(roundf((1280.0 - want.x) * 0.5), 720.0 - 8.0 - want.y)


func _toggle_lock() -> void:
	locked = not locked
	_refresh()


## Five other creatures for a coin
func _rotate() -> void:
	if phase != "prep" or coins < Game.ROTATE_PRICE:
		return
	coins -= Game.ROTATE_PRICE
	rotated += 1
	locked = false
	Snd.ui("paper", 0.8)
	_roll_shop()
	_refresh()


## Your own creatures you have not bought yet. One of them can always tear the veils of this combat (if you
## have such a creature at all), one is among your best; when there are not enough, volunteers fill up.
func _roll_shop() -> void:
	if _friendly():
		_own_cards()
		return
	var before: Array = shop.map(func(u: Variant) -> int: return int(u["id"]) if u != null else -9999)
	var pool: Array = Game.units.filter(func(u: Dictionary) -> bool: return not _is_owned(u))
	pool.shuffle()
	# (what was not in the shop a moment ago comes first)
	pool.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return not before.has(int(x["id"])) and before.has(int(y["id"])))
	var need := Game.wave_veils(planet_n, wins + 1)
	var pick: Array = []
	for e: String in need:
		var cand: Array = pool.filter(func(u: Dictionary) -> bool: return (u["species"] as Array).has(e) and not pick.has(u))
		cand.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return Game.elements(x) > Game.elements(y) if before.has(int(x["id"])) == before.has(int(y["id"])) else before.has(int(y["id"])))
		if not cand.is_empty() and pick.size() < 2:
			pick.append(cand[0])
	var best: Array = pool.filter(func(u: Dictionary) -> bool: return not pick.has(u) and not before.has(int(u["id"])))
	best.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return Game.unit_value(x) > Game.unit_value(y))
	if not best.is_empty():
		pick.append(best[0])
	for u: Dictionary in pool:
		if pick.size() < Game.SHOP_SIZE and not pick.has(u):
			pick.append(u)
	shop = pick
	while shop.size() < Game.SHOP_SIZE:
		shop.append(Game.mercenary(merc_id))
		merc_id -= 1
	shop.shuffle()
	_build_cards()


func _is_owned(u: Dictionary) -> bool:
	for o in owned:
		if o["id"] == u["id"]:
			return true
	return false


func _build_cards() -> void:
	# take the old cards out at once: for one frame old + new cards would double the shop's
	# width, which pushed the panel off the screen (shifted and cropped)
	for c in shop_box.get_children():
		shop_box.remove_child(c)
		c.queue_free()
	for i in shop.size():
		var u: Variant = shop[i]
		var card := PanelContainer.new()
		card.custom_minimum_size = CARD_SIZE
		card.clip_contents = true
		# (Dec 24) a card of the crew's file, on paper: every creature stands out from it
		UI.paper(card, func() -> Array: return [3 if u == null else 0, UI.INK_SOFT], 0.0)
		shop_box.add_child(card)
		if u == null:
			var sold := UI.label("sold", 15, UI.GREY.lightened(0.3))
			sold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			card.add_child(sold)
			continue
		card.mouse_entered.connect(func(): _show_detail(u))
		card.gui_input.connect(func(ev: InputEvent):
			var m := ev as InputEventMouseButton
			if m != null and m.pressed and m.button_index == MOUSE_BUTTON_RIGHT:
				_show_strengths(u, get_local_mouse_position()))
		# (Dec 24) a stage for the creature: its picture large on the left, in the light of its elements
		var body := Control.new()
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_child(body)
		var els: Array = u["species"]
		var ca := Color(Game.PLANETS[Game.planet_index(str(els[0]))]["accent"])
		var cb := Color(Game.PLANETS[Game.planet_index(str(els[els.size() - 1]))]["accent"])
		var price := _price(u)
		var can := phase == "prep" and coins >= price and _has_space()
		body.draw.connect(func():
			var cc := Vector2(48, 50)
			for q in 9:
				body.draw_circle(cc, 44.0 - q * 4.4, Color(ca.lerp(cb, q / 9.0).darkened(0.25), 0.050 if can else 0.024))
			body.draw_set_transform(Vector2(48, 82), 0.0, Vector2(1.0, 0.30))
			body.draw_circle(Vector2.ZERO, 34.0, Color(0.16, 0.12, 0.08, 0.42), true, -1.0, true)
			body.draw_arc(Vector2.ZERO, 37.0, 0, TAU, 48, Color(ca.darkened(0.45), 0.85), 2.0, true)
			body.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			CreatureSprites.draw(body, u, Vector2(48, 52), 31.0 * minf(1.0 + 0.05 * (els.size() - 1), 1.15), 1.0, ""))
		# (its picture lives as long as somebody looks at it)
		body.create_tween().set_loops().tween_callback(body.queue_redraw).set_delay(0.10)
		if not can:
			body.modulate = Color(1, 1, 1, 0.72)
		var info := VBoxContainer.new()
		info.position = Vector2(96, 4)
		info.add_theme_constant_override("separation", 0)
		info.mouse_filter = Control.MOUSE_FILTER_PASS
		body.add_child(info)
		var text_w := CARD_SIZE.x - 96.0 - 8.0
		var nl := UI.label(u["name"], 15, UI.INK)
		nl.add_theme_font_override("font", UI.bold_font())
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nl.custom_minimum_size = Vector2(text_w, 0)
		info.add_child(nl)
		var ll := UI.label("%d element%s" % [els.size(), "" if els.size() == 1 else "s"] if int(u["id"]) >= 0 else "volunteer", 12, UI.INK_RED if int(u["id"]) >= 0 else UI.INK_SOFT)
		info.add_child(ll)
		# the strength symbols get a fixed strip; many symbols are cut off instead of widening the card
		var strip := Control.new()
		strip.custom_minimum_size = Vector2(text_w, 20)
		strip.clip_contents = true
		strip.mouse_filter = Control.MOUSE_FILTER_PASS
		info.add_child(strip)
		strip.add_child(UI.strength_row(u["strengths"], 19.0))
		var b := UI.button("Buy   %d" % price if not _friendly() else "Take", UI.GOLD, Vector2(text_w, 28), 14)
		b.position = Vector2(96, CARD_SIZE.y - 35.0)
		b.size = Vector2(text_w, 28)
		b.disabled = not can
		b.pressed.connect(func(): _buy(i))
		body.add_child(b)
	_place_shop.call_deferred()


func _has_space() -> bool:
	return _board_count() < places or bench.has(null)


func _buy(i: int) -> void:
	var u: Variant = shop[i]
	if u == null or phase != "prep":
		return
	var price := _price(u)
	if coins < price or not _has_space():
		return
	coins -= price
	Snd.ui("coin", 0.7)
	owned.append(u)
	shop[i] = null
	if _board_count() < places:
		board[u["id"]] = _free_cell_for(u)
	else:
		bench[bench.find(null)] = u
	_refresh()


func _sell(u: Dictionary) -> void:
	coins += _price(u)
	Snd.ui("sell", 0.7)
	_remove_from_slots(u)
	owned = owned.filter(func(o): return o["id"] != u["id"])
	if _friendly():
		_own_cards()
	_refresh()


func _buy_place() -> void:
	var cost := Game.place_cost(places)
	if phase != "prep" or coins < cost or places >= Game.MAX_PLACES:
		return
	coins -= cost
	Snd.ui("place", 0.9)
	places += 1
	# a creature waiting on the bench jumps onto the new place
	for i in bench.size():
		if bench[i] != null:
			var u: Dictionary = bench[i]
			bench[i] = null
			board[u["id"]] = _free_cell_for(u)
			break
	_refresh()


# ================================================================== board helpers
func _board_count() -> int:
	return board.size()


func _unit_by_id(id: int) -> Variant:
	for u in owned:
		if u["id"] == id:
			return u
	return null


func _cell_taken(cell: Vector2i) -> bool:
	for id in board:
		if board[id] == cell:
			return true
	return false


## Close fighters in front (rows 4-5), long range in the back (rows 6-7)
func _free_cell_for(u: Dictionary) -> Vector2i:
	var far := float(ArenaSim.sheet(u)["far"])
	var rows: Array = [4, 5, 6, 7] if far < 7.7 else [6, 7, 5, 4]
	var order := [3, 5, 1, 6, 2, 7, 0, 4]
	for y in rows:
		for x in order:
			var c := Vector2i(x, y)
			if not _cell_taken(c):
				return c
	return Vector2i(0, 4)


func _remove_from_slots(u: Dictionary) -> void:
	board.erase(u["id"])
	for i in bench.size():
		if bench[i] != null and bench[i]["id"] == u["id"]:
			bench[i] = null


## Where a place of the arena is: in the world, and on the screen
func _spot(cell: Vector2i) -> Vector3:
	var p := ArenaSim.place(cell)
	return ArenaView.AT + Vector3(p.x, 0.0, p.y)


func _cell_px(cell: Vector2i) -> Vector2:
	return _proj(_spot(cell))


## The place the mouse means (also a little beside it, as long as it is on that side)
func _cell_at(p: Vector2) -> Vector2i:
	if p.y > SHOP_TOP - 4.0 or _bench_at(p) >= 0:
		return Vector2i(-1, -1)
	var w := _floor_at(p)
	var best := Vector2i(-1, -1)
	var bd := 2.2
	for y in Game.BOARD_ROWS:
		for x in Game.BOARD_COLS:
			var c := Vector2i(x, y)
			var d := _spot(c).distance_to(w)
			if d < bd:
				bd = d
				best = c
	return best


## The reserve: round places above the shop
func _bench_px(i: int) -> Vector2:
	return Vector2(40.0 + i * 52.0, SHOP_TOP - 34.0)


func _bench_at(p: Vector2) -> int:
	for i in Game.BENCH_SIZE:
		if _bench_px(i).distance_to(p) < 26.0:
			return i
	return -1


## The creature whose body is under the mouse: the nearest one to you counts
func _body_at(p: Vector2, l: Array) -> Variant:
	var best: Variant = null
	var low := -INF
	for e: Array in l:
		var foot := _cell_px(e[1])
		var k := _scale_w(_spot(e[1]))
		var tall := (actors.top(e[0]) if actors != null else 1.6) * k
		if Rect2(foot.x - 0.75 * k, foot.y - tall, 1.5 * k, tall + 0.4 * k).has_point(p) and foot.y > low:
			low = foot.y
			best = e[0]
	return best


func _unit_at(p: Vector2) -> Variant:
	if arena != null:
		return null
	var l: Array = []
	for id in board:
		var u: Variant = _unit_by_id(id)
		if u != null:
			l.append([u, board[id]])
	if phase == "prep":
		l.append_array(wave)
	var hit: Variant = _body_at(p, l)
	if hit != null:
		return hit
	var bi := _bench_at(p)
	if bi >= 0:
		return bench[bi]
	return null

const SIGN_GREEN := Color("#4f6b3c")


## The enamel sign at the top: what just happened
func _banner(text: String, col: Color) -> void:
	banner_l.text = text
	banner_c = col
	banner_l.reset_size()
	banner_l.queue_redraw()


# ================================================================== rounds
func _new_wave() -> void:
	if _friendly():
		_friend_wave()
		return
	wave = Game.enemy_wave(planet_n, wins + 1)
	field = BattleField.roll(planet_n, field_rng)
	CrewBank.wish(wave.map(func(w: Array) -> Dictionary: return w[0]))
	_field_look()
	_next_arena()
	if planet_n == Game.SUN and wins + 1 >= Game.WIN_ROUNDS:
		Snd.music("boss", 2.0)
		_banner("The last battle: the Umbra Overlord itself!", Retro.ORANGE)


## The place of the next combat: built now, while you prepare
func _next_arena() -> void:
	plan = absi(planet_n * 2 + (round_no - 1) + (hash(str(duel.get("code", ""))) % 6 if _friendly() else 0)) % ArenaMap.PLANS.size()
	if stage != null:
		stage.queue_free()
	var m := ArenaMap.new()
	m.setup(plan)
	Prof.note("arena %d" % plan)
	stage = ArenaStage.new()
	stage.position = ArenaView.AT
	vp.add_child(stage)
	stage.build(str(Game.PLANETS[planet_n]["id"]), m, planet_n)
	_battle_meadow(str(Game.PLANETS[planet_n]["id"]), stage, m)
	stage.set_prep(1.0)
	if stage.is_inside_tree():
		stage.warm(vp)


## The creature you will steer: the one you clicked, or the strongest on the board
func _lead_id() -> int:
	if board.has(lead):
		return lead
	var best := -999
	var v := -1.0
	for id: int in board:
		var u: Variant = _unit_by_id(id)
		if u != null and Game.unit_value(u) > v:
			v = Game.unit_value(u)
			best = id
	return best


func _start_fight() -> void:
	if phase != "prep":
		return
	_drop_drag()
	if board.is_empty() and (_friendly() or coins > 0):
		_banner("Take a creature first", Retro.RED)
		timer = maxf(timer, 8.0)
		return
	if _stationing():
		_station()
		return
	phase = "fight"
	var mine := []
	var first := _lead_id()
	for id in board:
		mine.append([_unit_by_id(id), board[id]])
	if _friendly():
		if str(duel["mode"]) == "fight":
			_keep_team()
			_even(mine)
	_close_info()
	for id2: int in board:                     # (nobody stands in two places at once)
		shown3d.erase(id2)
	for key in actors.actors:
		actors.revive(actors.actors[key]["u"])
	bfx.clear()
	sim = ArenaSim.new()
	sim.setup(mine, wave, field, plan, 0.85 if _friendly() else Game.umbra_skill(planet_n), 0.86)
	stage.map = sim.map                        # (the picture follows what breaks in this combat)
	arena = ArenaView.new()
	arena.bs = self
	arena.sim = sim
	arena.stage = stage
	arena.actors = actors
	arena.bfx = bfx
	arena.cam = cam3
	arena.practice = str(duel.get("mode", "")) == "practice"
	menu_box.visible = false
	_show_panels(false)
	add_child(arena)
	var n := 0
	for f in sim.fighters:
		if f.team == 0 and int(f.u["id"]) == first:
			n = f.idx
	arena.begin(n)
	Prof.note("the fight begins")
	arena.over.connect(_end_fight)
	top_layer.move_to_front()
	_refresh()


## Back to the board
func _leave_arena() -> void:
	if arena != null:
		arena.queue_free()
		arena = null
	sim = null
	bfx.clear()
	for key in actors.actors:
		actors.revive(actors.actors[key]["u"])
	if weather_fx != null and is_instance_valid(weather_fx):
		weather_fx.position = Vector3(0, weather_fx.position.y, 0)
	_show_panels(true)
	_fit_camera()
	_dark()


## The picture comes back out of the dark (another arena stands there now)
func _dark() -> void:
	if fade == null:
		fade = ColorRect.new()
		fade.color = Color(0.02, 0.02, 0.025)
		fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fade)
		move_child(fade, layer.get_index() + 1)
	fade.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(fade, "modulate:a", 0.0, 0.55)


func _show_panels(on: bool) -> void:
	for p: Control in panels:
		if is_instance_valid(p):
			p.visible = on
	layer.visible = on


func _end_fight() -> void:
	var won := sim.winner == 0
	if _friendly():
		_leave_arena()
		_finish_duel(won)
		return
	var text := ""
	if won:
		var reward := Game.win_reward(wins)
		wins += 1
		Orders.event("combat", {})
		coins += reward
		text = "Combat won!  +%d coins" % reward
	else:
		losses += 1
		var small := Game.LOSS_REWARD * Game.coin_scale()
		coins += small
		text = "Combat lost: one life gone  (+%d coin%s)" % [small, "" if small == 1 else "s"]
	_leave_arena()
	if wins >= Game.WIN_ROUNDS or losses >= Game.LIVES:
		_finish_battle()
		return
	Snd.ui("round_win" if won else "round_lose", 0.8)
	_next_round()
	_banner(text, SIGN_GREEN if won else Retro.RED)
	sign_t = 4.0


func _next_round() -> void:
	round_no += 1
	phase = "prep"
	timer = Game.PREP_TIME
	if locked:
		_build_cards()
	else:
		_roll_shop()
	banner_l.text = ""
	_new_wave()
	_refresh()


func _finish_battle() -> void:
	phase = "over"
	var pl: Dictionary = Game.PLANETS[planet_n]
	for c in over_box.get_children():
		c.queue_free()
	_close_info()
	_show_detail(null)
	var victory := wins >= Game.WIN_ROUNDS
	Snd.music("orbit", 3.0)
	Snd.sting("victory" if victory else "defeat")
	var freed_before := Game.conquered
	var reward := Game.battle_reward(planet_n, victory, wins)
	if replay:
		reward["coins"] = int(reward["coins"]) / 3
	Game.add_reward(reward)
	var lines: Array = []        # progress lines: [text, colour]
	if victory and replay:
		_banner("%s stays free!" % pl["name"], SIGN_GREEN)
		lines.append(["The Umbra came back and had to go again.", UI.GREEN])
	elif victory:
		_banner("%s is free!" % pl["name"], SIGN_GREEN)
		if planet_n == Game.SUN:
			Game.conquer(planet_n)
			Game.sun_freed = true
			Game.save_game()
			_banner("The Sun is free!", SIGN_GREEN)
			lines.append(["The Umbra Overlord is defeated - every planet is free again!", UI.GOLD])
			lines.append(["The Sun shines on all eight worlds. Nobody wears the ice, the thorns or the lightning of the animals any more but the animals themselves.", UI.TEXT])
			lines.append(["Your crew stays with you: keep exploring the freed planets, fill the field guides and breed legends.", UI.CYAN])
		else:
			Game.conquer(planet_n)
			lines.append(["You can now land on %s: catch its animals and genmod creatures with its element." % pl["name"], UI.GREEN])
			lines.append(["+%d shards  ·  +1 hybreeding energy" % Game.free_reward(planet_n), UI.PINK])
	elif replay:
		_banner("Defeat on %s" % pl["name"], Retro.RED)
		lines.append(["Your other creatures have driven them off: %s stays free." % pl["name"], UI.SOFT])
	else:
		_banner("Defeat on %s" % pl["name"], Retro.RED)
		lines.append(["Tip: bring creatures that tear their veils, breed hybrids with more elements, and let your wounds close behind a rock.", UI.SOFT])
	_show_end_screen(victory, reward, lines, freed_before)
	_refresh()


# ================================================================== end screen (victory / defeat)
var end_fx: Control = null
var end_t := 0.0
var end_win := false


## Full-screen animation: big VICTORY / DEFEAT, below it the rewards and your progress
func _show_end_screen(victory: bool, reward: Dictionary, lines: Array, freed_before: int) -> void:
	end_win = victory
	end_t = 0.0
	var pl: Dictionary = Game.PLANETS[planet_n]
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	# (Dec 24) you see the planet itself: the smoke of the Umbra tears off it and it shines again -
	# or closes over it
	var pid := str(pl["id"])
	var sk := Cosmos.sky(Vector2(-0.1, 0.1), 0.6 if victory else 0.0, Vector2(0.12 + planet_n * 0.11, 0.48))
	(sk.material as ShaderMaterial).set_shader_parameter("bright", 0.7 if victory else 0.35)
	sk.modulate.a = 0.0
	root.add_child(sk)
	root.create_tween().tween_property(sk, "modulate:a", 1.0, 0.6)
	# (Dec 24) freed: a poster unfolds behind the planet, as the light comes back
	if victory:
		var po := Retro.poster(root, Vector2(330, 420))
		(po.material as ShaderMaterial).set_shader_parameter("k", 0.0)
		var pw := root.create_tween()
		pw.tween_interval(1.5)
		pw.tween_method(func(k: float): (po.material as ShaderMaterial).set_shader_parameter("k", k), 0.0, 1.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var gb := Cosmos.globe(pid, 205.0 if pid != "sun" else 150.0, Vector3(-0.62, -0.40, 0.55))
	gb.position = Vector2(330, 420)
	gb.modulate.a = 0.0
	root.add_child(gb)
	root.create_tween().tween_property(gb, "modulate:a", 1.0, 0.7)
	Cosmos.set_param(gb, "umbra", 1.0 if victory else 0.55)
	Cosmos.set_param(gb, "dimmed", 0.25)
	var gt := root.create_tween()
	gt.tween_interval(0.9)
	gt.tween_method(func(k: float):
		Cosmos.set_param(gb, "umbra", 1.0 - k if victory else 0.55 + 0.45 * k)
		Cosmos.set_param(gb, "dimmed", 0.25 * (1.0 - k) if victory else 0.25 + 0.3 * k), 0.0, 1.0, 3.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# rays and sparks (victory) or falling ash (defeat), drawn every frame
	end_fx = Control.new()
	end_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_fx.draw.connect(_draw_end_fx)
	root.add_child(end_fx)

	# title and what happened
	var title := UI.label(("%s IS FREE" % str(pl["name"]).to_upper()) if victory else ("%s stays dark" % pl["name"] if not replay else "Not this time"), 64, UI.TEXT)
	title.add_theme_font_override("font", UI.bold_font())
	title.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.03, 0.9))
	title.add_theme_constant_override("outline_size", 0 if victory else 14)
	title.position = Vector2(64, 36)
	title.modulate.a = 0.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title)
	var tt := root.create_tween()
	tt.tween_interval(0.5)
	tt.tween_property(title, "modulate:a", 1.0, 0.9)
	var sub := UI.label("ПЛАНЕТА СВОБОДНА  ·  the light came back" if victory else "Defeat  ·  the Umbra closes over it", 22, Color("#ecdcb8") if victory else UI.RED)
	sub.position = Vector2(68, 126)
	sub.modulate.a = 0.0
	root.add_child(sub)
	root.create_tween().tween_property(sub, "modulate:a", 1.0, 0.6).set_delay(1.3)
	# a freed planet: its mission patch is sewn on
	if victory and Game.conquered > freed_before and planet_n < 8:
		var pv := SubViewport.new()
		pv.size = Vector2i(Cockpit.ATLAS)
		pv.disable_3d = true
		pv.transparent_bg = true
		pv.render_target_update_mode = SubViewport.UPDATE_ONCE
		root.add_child(pv)
		var pa := CockpitPanels.new()
		pa.only_patches = true
		pa.size = Cockpit.ATLAS
		pv.add_child(pa)
		var at := AtlasTexture.new()
		at.atlas = pv.get_texture()
		at.region = Rect2(planet_n * 200.0, 1040, 200, 200)
		var pic := TextureRect.new()
		pic.texture = at
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.size = Vector2(168, 168)
		pic.pivot_offset = Vector2(84, 84)
		pic.position = Vector2(440, 512)
		pic.scale = Vector2(3.0, 3.0)
		pic.modulate.a = 0.0
		pic.rotation = 0.6
		root.add_child(pic)
		var ptw := root.create_tween()
		ptw.tween_interval(3.6)
		ptw.tween_property(pic, "modulate:a", 1.0, 0.12)
		ptw.parallel().tween_property(pic, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ptw.parallel().tween_property(pic, "rotation", -0.10, 0.42)

	# panel with rewards and progress
	var panel := UI.panel(UI.GOLD if victory else UI.RED)
	panel.custom_minimum_size = Vector2(560, 0)
	panel.position = Vector2(660, 172)
	panel.modulate.a = 0.0
	root.add_child(panel)
	var pt := root.create_tween()
	pt.tween_property(panel, "modulate:a", 1.0, 0.5).set_delay(0.9)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	vb.add_child(UI.label("Rewards", 22, UI.GOLD))
	var rew := HBoxContainer.new()
	rew.add_theme_constant_override("separation", 10)
	vb.add_child(rew)
	rew.add_child(UI.icon("coin", 34.0))
	var coin_l := UI.label("+0", 26, UI.GOLD)
	coin_l.custom_minimum_size = Vector2(110, 0)
	rew.add_child(coin_l)
	rew.add_child(UI.icon("gem", 34.0))
	var gem_l := UI.label("+0", 26, Color("#b9d3cf"))
	rew.add_child(gem_l)
	var ct := root.create_tween()
	ct.tween_interval(1.3)
	ct.tween_method(func(v: float): coin_l.text = "+%d" % int(v), 0.0, float(reward["coins"]), 1.0)
	ct.tween_method(func(v: float): gem_l.text = "+%d" % int(v), 0.0, float(reward["gems"]), 0.4)
	vb.add_child(UI.label("You now have %d coins and %d gems" % [Game.coins, Game.gems], 14, UI.SOFT))

	vb.add_child(HSeparator.new())
	vb.add_child(UI.label("Progress", 22, UI.CYAN))
	vb.add_child(UI.label("Combats won: %d / %d   ·   Lives left: %d / %d" % [wins, Game.WIN_ROUNDS, Game.LIVES - losses, Game.LIVES], 16, UI.TEXT))
	vb.add_child(UI.label("Planets freed: %d / %d" % [Game.conquered, Game.SUN], 16, UI.TEXT))
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(Game.SUN)
	bar.value = float(freed_before)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(526, 14)
	UI.bar_styles(bar, UI.GREEN)
	vb.add_child(bar)
	if Game.conquered > freed_before:
		root.create_tween().tween_property(bar, "value", float(Game.conquered), 0.9).set_delay(1.6).set_trans(Tween.TRANS_CUBIC)
	for ln in lines:
		vb.add_child(UI.wrap_label(ln[0], 16, ln[1], 526))

	# buttons
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var map_b: Button = UI.primary("Galaxy map", UI.GOLD, Vector2(526, 50), 18) if victory else UI.button("Galaxy map", UI.CYAN, Vector2(168, 48), 17)
	if victory and planet_n == Game.SUN and not replay:
		map_b.text = "The light is back"
		map_b.pressed.connect(func(): Prologue.play(main, main._map_now, "epilogue"))
	else:
		map_b.pressed.connect(func(): main.show_map())
	row.add_child(map_b)
	if not victory:
		var again := UI.button("Try again", UI.GOLD, Vector2(168, 48), 17)
		again.pressed.connect(func(): main.show_battle(planet_n))
		row.add_child(again)
		var lab := UI.button("Hybreeding", UI.PINK, Vector2(168, 48), 17)
		lab.pressed.connect(func(): main.show_breed())
		row.add_child(lab)


func _draw_end_fx() -> void:
	if end_fx == null:
		return
	var c := Vector2(330, 420)
	if end_win:
		# the light breaks out around the planet, sparks of it fly away
		var a := smoothstep(1.2, 4.2, end_t)
		var col := Color(Game.PLANETS[planet_n]["accent"]).lerp(UI.GOLD, 0.45)
		for i in 5:
			var k := fposmod(end_t * 0.22 + i * 0.2, 1.0)
			end_fx.draw_arc(c, 212.0 + k * 190.0, 0, TAU, 128, Color(col, 0.22 * a * (1.0 - k) * (1.0 - k)), 2.0 + 10.0 * (1.0 - k), true)
		for i in 70:
			var k := fmod(end_t * (0.10 + 0.05 * (i % 5)) + i * 0.137, 1.0)
			var ang := i * 2.399 + sin(end_t * 0.4 + i) * 0.1
			var p := c + Vector2(cos(ang), sin(ang)) * (206.0 + pow(k, 0.7) * 330.0)
			end_fx.draw_circle(p, 2.4 * (1.0 - k) + 0.5, Color(col.lerp(Color.WHITE, 0.4), sin(k * PI) * a * 0.9), true, -1.0, true)
		# the smoke that is torn off
		var w := smoothstep(0.9, 2.2, end_t) * (1.0 - smoothstep(3.2, 5.6, end_t))
		if w > 0.0:
			for i in 46:
				var ang2 := i * 2.399
				var k2 := clampf((end_t - 0.9 - (i % 7) * 0.22) / 3.4, 0.0, 1.0)
				var q := c + Vector2(cos(ang2 + k2 * 0.9), sin(ang2 + k2 * 0.9)) * (190.0 + k2 * 380.0)
				end_fx.draw_circle(q, 16.0 + 40.0 * k2, Color(0.10, 0.03, 0.18, 0.16 * w * (1.0 - k2)))
	else:
		# slowly falling ash
		for i in 90:
			var x := fmod(i * 97.3, 1280.0) + sin(end_t * 0.7 + i) * 18.0
			var y := fmod(i * 53.1 + end_t * (16.0 + (i % 5) * 9.0), 760.0) - 20.0
			end_fx.draw_circle(Vector2(x, y), 1.2 + (i % 3) * 0.8, Color(0.62, 0.50, 0.66, 0.30), true, -1.0, true)


## "Reward: (coin) +40  (gem) +0"
func _add_reward_row(r: Dictionary) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.add_child(UI.label("Reward:", 17, UI.TEXT))
	hb.add_child(UI.icon("coin", 24.0))
	hb.add_child(UI.label("+%d" % int(r["coins"]), 18, UI.GOLD))
	if int(r["gems"]) > 0:
		hb.add_child(UI.icon("gem", 24.0))
		hb.add_child(UI.label("+%d" % int(r["gems"]), 18, Color("#b9d3cf")))
	over_box.add_child(hb)


func _refresh() -> void:
	if _friendly():
		_refresh_friendly()
		return
	var hearts := ""
	for i in Game.LIVES:
		hearts += "♥ " if i < Game.LIVES - losses else "♡ "
	round_l.text = "Round %d   ·   Wins %d / %d   ·   Lives %s" % [round_no, wins, Game.WIN_ROUNDS, hearts.strip_edges()]
	coins_l.text = str(coins)
	places_l.text = "Seats %d/%d" % [_board_count(), places]
	var cost := Game.place_cost(places)
	if places >= Game.MAX_PLACES:
		place_b.text = "All"
		place_b.disabled = true
	else:
		place_b.text = "Seat  %d" % cost
		place_b.disabled = phase != "prep" or coins < cost
	fight_b.disabled = phase != "prep"
	rot_b.disabled = phase != "prep" or coins < Game.ROTATE_PRICE
	UI.set_icon(lock_b, "lock" if locked else "unlock", UI.GOLD if locked else UI.CYAN)
	lock_b.tooltip_text = "Shop locked: same creatures next round (click to unlock)" if locked else "Lock the shop: keep these creatures for the next round"
	if phase != "over":
		wave_l.text = "Combat %d  ·  %d Umbra, %d element%s" % [wins + 1, wave.size(), Game.elements(wave[0][0]) if wave.size() > 0 else 1, "" if wave.size() > 0 and Game.elements(wave[0][0]) == 1 else "s"]
	else:
		wave_l.text = ""
	_build_cards()
	_update_side()


# ================================================================== loop + input
func _process(delta: float) -> void:
	t += delta
	match phase:
		"prep" when _friendly():
			timer_l.text = "Take your time"
		"prep":
			if not get_children().any(func(c: Node) -> bool: return c is Armoury):
				timer -= delta
			timer_l.text = "Prepare: %d s" % int(ceil(maxf(timer, 0.0)))
			timer_l.add_theme_color_override("font_color", UI.RED if timer < 8.0 else UI.CYAN)
			if timer <= 0.0:
				_start_fight()
		"fight":
			timer_l.text = ""
		"over":
			timer_l.text = ""
			end_t += delta
			if end_fx != null:
				end_fx.queue_redraw()
	if drag_u == null and phase != "over":
		var u: Variant = _unit_at(get_local_mouse_position())
		if u != null and (hover_u == null or u["id"] != hover_u["id"]):
			hover_u = u
			_show_detail(u)
	if sign_t > 0.0:
		sign_t -= delta
		if sign_t <= 0.0 and phase == "prep":
			banner_l.text = ""
	_update_actors(delta)
	layer.queue_redraw()
	top_layer.queue_redraw()


## Any click closes the strengths window (a right-click on a creature opens a new one)
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and info_pop != null:
		_close_info()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		var ru: Variant = _unit_at(mb.position)
		if ru != null:
			_show_strengths(ru, mb.position)
		return
	if phase != "prep" or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		var u: Variant = _unit_at(mb.position)
		if u != null and _is_owned(u):
			drag_u = u
			drag_from = mb.position
			Snd.ui("pick", 0.7)
	elif drag_u != null:
		if board.has(drag_u["id"]) and drag_from.distance_to(mb.position) < 8.0:
			lead = int(drag_u["id"])          # (only clicked: this is the one you steer)
		_drop(mb.position)


func _drop_drag() -> void:
	drag_u = null


## Drop a dragged creature on a place of the arena, in the reserve, or on the shop (= sell)
func _drop(p: Vector2) -> void:
	var u: Dictionary = drag_u
	drag_u = null
	if _sell_zone().has_point(p):
		_sell(u)
		return
	Snd.ui("place", 0.6)
	var on_board := board.has(u["id"])
	var bench_i := -1
	for i in bench.size():
		if bench[i] != null and bench[i]["id"] == u["id"]:
			bench_i = i
	var cell := _cell_at(p)
	if cell.x >= 0 and cell.y >= Game.BOARD_ROWS / 2:
		var other: Variant = null
		for id in board:
			if board[id] == cell:
				other = _unit_by_id(id)
		if other != null and other["id"] == u["id"]:
			return
		if on_board:
			if other != null:
				board[other["id"]] = board[u["id"]]
			board[u["id"]] = cell
		else:
			if other != null:            # swap with the bench
				board.erase(other["id"])
				bench[bench_i] = other
				board[u["id"]] = cell
			elif _board_count() < places:
				bench[bench_i] = null
				board[u["id"]] = cell
			else:
				_banner("No free seat - buy one first!", Retro.RED)
		_refresh()
		return
	var bi := _bench_at(p)
	if bi >= 0:
		var other: Variant = bench[bi]
		if on_board:
			var old: Vector2i = board[u["id"]]
			board.erase(u["id"])
			bench[bi] = u
			if other != null:
				board[other["id"]] = old
		elif bench_i >= 0:
			bench[bench_i] = other
			bench[bi] = u
		_refresh()


# ================================================================== drawing (over the 3D view)
func _draw_layer() -> void:
	var font := UI.bold_font()
	if banner_l.text == "" and not _stationing():
		var up := _proj(_spot(Vector2i(0, 0)) + Vector3(0, 2.3, 0))
		var who := "the Umbra" if not _friendly() else "training team" if _training() else str(duel["name"]) + "'s team"
		_text(font, Vector2(540, maxf(up.y - 4.0, 66.0)), who, 200, 15, Color(UI.RED).lightened(0.35))
	# while you hold a creature: the places where it can stand, and the one it will take
	if drag_u != null:
		var over := _cell_at(get_local_mouse_position())
		for y in range(Game.BOARD_ROWS / 2, Game.BOARD_ROWS):
			for x in Game.BOARD_COLS:
				var c := Vector2i(x, y)
				_ground_ring(_spot(c), 0.62 if c == over else 0.20, Color(UI.GOLD, 0.95) if c == over else Color(0.75, 0.93, 0.98, 0.55), c == over)
	_draw_bench(font)
	_draw_prep()
	# the one you will steer
	var li := _lead_id()
	if phase == "prep" and board.has(li) and (drag_u == null or int(drag_u["id"]) != li) and not _stationing():
		var lw := _spot(board[li])
		var lu: Variant = _unit_by_id(li)
		var lp := _proj(lw + Vector3(0, actors.top(lu) if lu != null else 1.6, 0)) + Vector2(0, -10.0 + sin(t * 3.5) * 3.0)
		layer.draw_colored_polygon(PackedVector2Array([lp, lp + Vector2(-9, -13), lp + Vector2(9, -13)]), UI.GOLD)
		_text(font, lp + Vector2(-60, -18), "you", 120, 15, UI.GOLD)


## A ring that lies on the ground
func _ground_ring(at: Vector3, r: float, c: Color, fill := false) -> void:
	var l := PackedVector2Array()
	for i in 28:
		var a := i * TAU / 28.0
		l.append(_proj(at + Vector3(cos(a) * r, 0.03, sin(a) * r)))
	if fill:
		layer.draw_colored_polygon(l, Color(c, 0.28))
	l.append(l[0])
	layer.draw_polyline(l, c, 2.5 if fill else 1.5, true)


## The reserve: creatures you have bought but that do not fight
func _draw_bench(font: Font) -> void:
	if _friendly():
		return
	var any := bench.any(func(u: Variant) -> bool: return u != null)
	if not any and drag_u == null:
		return
	_text(font, _bench_px(0) + Vector2(-24, -31), "Reserve", 200, 13, UI.SOFT, HORIZONTAL_ALIGNMENT_LEFT)
	var m := get_local_mouse_position()
	for i in bench.size():
		var c := _bench_px(i)
		layer.draw_circle(c, 23.0, Color(0.07, 0.065, 0.06, 0.78), true, -1.0, true)
		layer.draw_arc(c, 23.0, 0, TAU, 40, UI.GOLD if drag_u != null and c.distance_to(m) < 26.0 else Color(0.85, 0.80, 0.68, 0.45), 1.8, true)
		var u: Variant = bench[i]
		if u != null and (drag_u == null or drag_u["id"] != u["id"]):
			CreatureSprites.draw(layer, u, c + Vector2(0, 3), 15.0, 1.0, "")


## Above the panels: the creature you drag (over the shop: it is sold when you drop it)
func _draw_top() -> void:
	if drag_u == null:
		return
	var font := UI.font()
	var m := get_local_mouse_position()
	if _sell_zone().has_point(m):
		var sz := _sell_zone()
		top_layer.draw_rect(sz, Color(UI.RED, 0.22))
		top_layer.draw_rect(sz, Color(UI.RED, 0.9), false, 2.0)
		var what := "Sell: +%d coins" % Game.unit_price(drag_u) if not _friendly() else "Back to the crew"
		top_layer.draw_string_outline(font, m + Vector2(-100, -44), what, HORIZONTAL_ALIGNMENT_CENTER, 200, UI.fs(15), 5, Color.BLACK)
		top_layer.draw_string(font, m + Vector2(-100, -44), what, HORIZONTAL_ALIGNMENT_CENTER, 200, UI.fs(15), UI.GOLD)
	CreatureSprites.draw(top_layer, drag_u, m, 26.0, 1.0, "")


func _text(font: Font, at: Vector2, txt: String, width: float, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	layer.draw_string_outline(font, at, txt, align, width, UI.fs(size), 5, Color(0, 0, 0, 0.85))
	layer.draw_string(font, at, txt, align, width, UI.fs(size), col)


## A creature standing on the floor at screen point `foot`, k = its size factor there
func _unit_on(u: Dictionary, foot: Vector2, k: float, team: int) -> void:
	var r := minf(Art.unit_radius(u, 19.0), 25.0) * k / 34.0
	CreatureSprites.draw(layer, u, foot - Vector2(0, r * 0.95), r, 1.0 if team == 0 else -1.0, "")


## Where a dragged creature can be dropped to sell it: the shop
func _sell_zone() -> Rect2:
	return shop_panel.get_global_rect() if shop_panel else Rect2(12, SHOP_TOP, 1256, 140)


func _draw_prep() -> void:
	var items: Array = wave.map(func(w: Array) -> Array: return [w[0], w[1], 1])
	for id in board:
		var u: Variant = _unit_by_id(id)
		if u != null and (drag_u == null or drag_u["id"] != id):
			items.append([u, board[id], 0])
	items.sort_custom(func(a: Array, b: Array) -> bool: return (a[1] as Vector2i).y < (b[1] as Vector2i).y)
	for it: Array in items:
		if not shown3d.has(it[0]["id"]):
			_unit_on(it[0], _cell_px(it[1]), _scale_w(_spot(it[1])), int(it[2]))


# ================================================================== the 3D battlefield
## You choose your team in the arena where the fight will be: a 3D scene (own world) with the ground of the
## planet, its rocks, plants, sky and sun. While you choose, the camera looks up the whole field from behind
## your side; when the fight begins it flies down to your creature (ArenaView).
const PREP_PITCH := 35.0               # camera angle above the floor (degrees)

var vp: SubViewport
var cam3: Camera3D
var view3d: TextureRect
var layer: Control                     # the 2D drawing over the 3D view (creatures, bars, effects)


func _build_3d() -> void:
	var pl: Dictionary = Game.PLANETS[planet_n]
	var pid := str(pl["id"])
	# (Dec 22) the planet's natural colours, a little richer (its "vivid" original was neon)
	var biome: Dictionary = Biomes.get_biome(pid)
	vp = SubViewport.new()
	var ws := Vector2i(get_window().size) if get_window() else Vector2i(1280, 720)
	vp.size = Vector2i(maxi(ws.x, 1280), maxi(ws.y, 720))
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	VpTuner.attach(vp)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	view3d = TextureRect.new()
	view3d.texture = vp.get_texture()
	view3d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view3d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view3d.stretch_mode = TextureRect.STRETCH_SCALE
	view3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view3d)
	layer = Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.draw.connect(_draw_layer)
	add_child(layer)
	# sky, haze, light of the planet
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(biome.get("sky_top", Color("#203050")))
	psm.sky_horizon_color = Color(biome.get("sky_horizon", Color("#8090b0")))
	psm.ground_horizon_color = Color(biome.get("ground_horizon", Color("#404040")))
	psm.ground_bottom_color = Color(biome.get("ground_horizon", Color("#404040"))).darkened(0.4)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(biome.get("ambient", Color("#808080")))
	# (Dec 23) never so bright that the lines of the field wash out (Verdis, Solara, Glacia by day)
	var al := env.ambient_light_color.srgb_to_linear().get_luminance()
	env.ambient_light_energy = minf(float(biome.get("ambient_energy", 0.6)) * 0.9, 0.20 / maxf(al, 0.05))
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# (Dec 22) no haze over the board: the fog laid the sky's colour over the whole field like a
	# veil - only the far background fades a little (fog_depth is not in this renderer: a very thin fog)
	env.fog_enabled = true
	env.fog_light_color = Color(biome.get("sky_horizon", Color("#8090b0")))
	env.fog_density = 0.002
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	env3 = env
	sky3 = psm
	# (the grass works out its own light from the sky)
	var am := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	ExploreShaders.set_sky(Vector4(0.0, 2.0, 0.0, 150.0), Vector4(0.0, 1.0, 0.0, 1.0), Vector3(am.r, am.g, am.b) * 1.05, Vector3(am.r, am.g, am.b) * 0.5)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(biome.get("sun_color", Color.WHITE))
	sun.light_energy = clampf(float(biome.get("sun_energy", 1.0)) * 0.85, 0.55, 0.88)
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(35.0), 0)
	sun.shadow_enabled = true
	# (one shadow map for the whole board: the default 4 cascades drew every creature 4 more
	# times for its shadow - the board is small and seen from one fixed camera)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 52.0
	vp.add_child(sun)
	sun3 = sun
	base_look = {"sun_e": sun.light_energy, "sun_c": sun.light_color, "amb_e": env.ambient_light_energy, "amb_c": env.ambient_light_color,
		"top": psm.sky_top_color, "hor": psm.sky_horizon_color, "fog": env.fog_density, "fog_c": env.fog_light_color}
	# the ground of the planet
	# (the planet's MAIN colours are terrain low / high / steep - "zones" only lists the other,
	# smaller regions; using zones[0] gave Aquora its pale beach-sand floor)
	var tc: Dictionary = biome.get("terrain", {})
	var low: Color = tc.get("low", Color("#6a6050"))
	var high: Color = tc.get("high", Color("#9a9080"))
	var steep: Color = tc.get("steep", Color("#4a4038"))
	var island := bool(tc.get("island", false))
	# the terrain darkens its colours by its detail noise - the floor does the same
	var shade := 1.0 - float(tc.get("detail", 0.25)) * 0.25
	low = low.darkened(1.0 - shade)
	high = high.darkened(1.0 - shade)
	steep = steep.darkened(1.0 - shade)
	low = _richer(low)
	high = _richer(high)
	steep = _richer(steep)
	if pid == "sun":
		low = Color("#b0601a")
		high = Color("#ffd060")
		steep = Color("#702a08")
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 240)
	ground.mesh = pm
	# (Dec 23) the same scanned soil and the same meadow as on the planet
	var mk: Dictionary = Meadow.KIND.get(pid, {})
	if pid == "sun":
		ground.material_override = Looks.flat_ground(pid, Color("#4a3022"), Color("#6e4a2c"), 0.4, false, Color("#ff7a18") * 0.7)
	else:
		var veg := Color(mk.get("deep", low)).lerp(mk.get("light", high), 0.35)
		ground.material_override = Looks.flat_ground(pid, _calm(_grey(_soil_of(pid, steep), 0.5 if pid == "ferrum" else 0.2), 0.2), _calm(_grey(veg, 0.5 if pid == "ferrum" else 0.2), 0.16), clampf(float(mk.get("cover", 0.3)), 0.0, 0.92), false, Color("#ff5a14") * 0.12 if pid == "ferrum" else Color.BLACK)
	vp.add_child(ground)
	# (Jan 1) one faint lamp over everything, always on: the graphics driver has one program for a surface
	# with a lamp near it and another one without. When the first flash of a fight made it change, the
	# picture stood still for seconds
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 9, 0)
	lamp.omni_range = 70.0
	lamp.light_energy = 0.03
	lamp.light_specular = 0.0
	vp.add_child(lamp)
	_scatter_props(biome, Color(pl["accent"]))
	actors = BattleActors.new()
	vp.add_child(actors)
	bfx = BattleFX.new()
	vp.add_child(bfx)
	bfx.warm_up.call_deferred(Vector3(0, -0.6, 0))
	cam3 = Camera3D.new()
	cam3.fov = 42.0
	cam3.far = 400.0
	vp.add_child(cam3)
	cam3.current = true
	if is_inside_tree():                 # (Commission only wants the place, not the page)
		_fit_camera()



## A colour a little more saturated (the board's ground should not look washed out)
func _richer(c: Color) -> Color:
	return Color.from_hsv(c.h, clampf(c.s * 1.25 + 0.04, 0.0, 1.0), clampf(c.v * 1.04, 0.0, 1.0), c.a)


## Rocks, plants and crystals of the planet around the battlefield (never on the board)
func _scatter_props(biome: Dictionary, accent: Color) -> void:
	var kinds: Array = []
	for e: Array in biome.get("props", []):
		var k := str(e[0])
		if k in ["cliff", "cave", "rock_arch", "ice_arch", "glacier", "basalt", "metal_spire", "rock_spire", "light_pillar", "geyser", "pebbles"] or k.begins_with("aq_") or k in ["sea_fan", "tube_sponge", "coral", "kelp"]:
			continue
		kinds.append(k)
	if kinds.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = planet_n * 977 + 5
	var made := 0
	var tries := 0
	# only a hint of the planet: a few plants and rocks behind the arena and beside it, never where they
	# could stand in front of it
	while made < 16 and tries < 400:
		tries += 1
		var p := Vector3(rng.randf_range(-30.0, 30.0), 0.0, rng.randf_range(-38.0, 6.0))
		if absf(p.x) < ArenaMap.W * ArenaMap.TILE * 0.5 + 3.5 and p.z > -ArenaMap.H * ArenaMap.TILE * 0.5 - 4.0:
			continue
		var kind: String = kinds[rng.randi() % kinds.size()]
		var n: Node3D = WorldProps.make(kind, rng, accent)
		if n == null:
			continue
		var rocky := kind in ["boulder", "snow_rock", "beach_rock", "jungle_rock", "dark_rock", "glass_rock", "debris", "ore_deposit", "mineral", "reef_rock", "ice_spike", "crystal_field", "glow_ice", "sun_crystal", "charged_crystal", "savanna_rock"]
		var sc := (0.55 if rocky else SphereWorld.PLANT_SCALE * 2.6) * rng.randf_range(0.8, 1.3)
		n.scale = Vector3.ONE * sc
		n.position = p
		n.rotation.y = rng.randf() * TAU
		vp.add_child(n)
		made += 1


## A stone dark enough that the coloured fields and the creatures stand out against it
static func _calm(c: Color, most: float) -> Color:
	var l := c.srgb_to_linear()
	var y := l.get_luminance()
	return c if y <= most else Color(l.r * most / y, l.g * most / y, l.b * most / y).linear_to_srgb()


## A colour with less colour in it (k = 1: grey of the same brightness)
static func _grey(c: Color, k: float) -> Color:
	var y := c.r * 0.30 + c.g * 0.59 + c.b * 0.11
	return Color(lerpf(c.r, y, k), lerpf(c.g, y, k), lerpf(c.b, y, k), c.a)


static func _soil_of(pid: String, steep: Color) -> Color:
	return {"pebble": Color("#8a7d70"), "glacia": Color("#c4d6e2"), "mycelia": Color("#4c3a4a"), "aquora": Color("#a08a62"), "verdis": Color("#5a4630"),
		"ferrum": Color("#4a342a"), "voltara": Color("#4a4660"), "solara": Color("#b8925a")}.get(pid, steep)


## Real grass and flowers of the planet around the arena, thick at its foot and to the sides
func _battle_meadow(pid: String, into: Node3D, m: ArenaMap) -> void:
	if not Meadow.KIND.has(pid):
		return
	var conf: Dictionary = Meadow.KIND[pid]
	ExploreShaders.ensure_globals()
	var rng := RandomNumberGenerator.new()
	rng.seed = planet_n * 31 + 9
	var down := Vector3(0, -4000, 0)
	# (Dec 24: the dry worlds have needles of ice, glass or metal and crystals instead of grass and flowers)
	var nd: Dictionary = conf.get("needle", {})
	var mat := ExploreShaders.material("needle" if not nd.is_empty() else "grass", {"height": float(conf["h"]) * 1.35, "width": float(conf["w"]) * 1.9, "reach": 400.0, "thin_a": 200.0, "thin_b": 300.0, "centre": down,
		"glow": Color(conf.get("glow", Color.BLACK)) * float(conf.get("glow_e", 0.0))})
	for key: String in nd:
		mat.set_shader_parameter(key, nd[key])
	var deep := Color(conf["deep"]).srgb_to_linear()
	var light := Color(conf["light"]).srgb_to_linear()
	var dry := Color(conf["dry"]).srgb_to_linear()
	var patch := FastNoiseLite.new()
	patch.seed = planet_n + 3
	patch.frequency = 0.09
	var cover := float(conf["cover"])
	var fl: Array = conf["flowers"]
	var bufs: Array = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var fbuf: Array = []
	for f in fl:
		fbuf.append(PackedFloat32Array())
	var half := Vector2(ArenaMap.W, ArenaMap.H) * ArenaMap.TILE * 0.5
	for i in 11500:
		var p := Vector2(rng.randf_range(-31.0, 31.0), rng.randf_range(-40.0, 19.0))
		var d := maxf(absf(p.x) - half.x, absf(p.y) - half.y)
		if d < 0.0:
			# between the rocks: short and thin, so that one can see who stands there
			if conf.get("bare", false) or m.kind(p) != ArenaMap.FREE or m.kind(p + Vector2(0.25, 0.25)) == ArenaMap.POOL or m.kind(p - Vector2(0.25, 0.25)) == ArenaMap.POOL or rng.randf() < 0.35:
				continue
		if rng.randf() > exp(-maxf(d, 0.0) * 0.045):
			continue
		var grown := patch.get_noise_2dv(p) * 0.75 + 0.5 >= 1.0 - cover - 0.05
		if not grown and (nd.is_empty() or rng.randf() > 0.10):
			continue
		var a := rng.randf() * TAU
		var tone := clampf(patch.get_noise_2dv(p * 2.3 + Vector2(40, 9)) * 0.9 + 0.5, 0.0, 1.0)
		var c := deep.lerp(light, tone).lerp(dry, maxf(0.0, patch.get_noise_2dv(p * 1.4 + Vector2(7, 70))) * 0.8)
		# (every kind of tuft has its own third of the field: what you do not see is not drawn)
		var bi := 0 if p.y < -13.0 else 1 if p.y < 2.0 else 2
		var b: PackedFloat32Array = bufs[bi]
		if grown:
			b.append_array(PackedFloat32Array([cos(a), 0, sin(a), p.x, 0, 1, 0, 0.0, -sin(a), 0, cos(a), p.y, c.r, c.g, c.b, rng.randf_range(0.7, 1.15) * (0.55 if d < 0.0 else 1.0)]))
			bufs[bi] = b
		if not grown or rng.randf() < (0.22 if nd.is_empty() else 0.05):
			var q := int(clampf((patch.get_noise_2dv(p * 0.8 + Vector2(90, 5)) * 0.8 + 0.5) * fl.size(), 0, fl.size() - 1))
			var s := rng.randf_range(1.0, 1.5) * (1.0 if nd.is_empty() else 1.7)
			var fc: Color = Color(fl[q][1]).srgb_to_linear()
			var fb: PackedFloat32Array = fbuf[q]
			fb.append_array(PackedFloat32Array([cos(a) * s, 0, sin(a) * s, p.x + 0.15, 0, s, 0, 0.0, -sin(a) * s, 0, cos(a) * s, p.y + 0.1, 1, 1, 1, 1, fc.r, fc.g, fc.b, 1.0]))
			fbuf[q] = fb
	for i in 3:
		# (Jan 2: a blade is one triangle, from 15 m above nobody sees that it does not bend)
		var tm := Meadow.tuft_mesh(rng, 14, 1)
		tm.surface_set_material(0, mat)
		_field_mm(tm, bufs[i], 16, into)
	for q in fl.size():
		if Minerals.KINDS.has(str(fl[q][0])):
			var kd := str(fl[q][0])
			var cm := Minerals.make(rng, kd, false, float(Meadow.SMALL.get(kd, 0.0)))
			cm.surface_set_material(0, Minerals.material(kd, 400.0, Color.WHITE, false, 1.0 + float(fl[q][4]) * 8.0, minf(float(fl[q][4]), 1.0)))
			_field_mm(cm, fbuf[q], 20, into)
			continue
		var fm := Blossom.make(rng, str(fl[q][0]), Color(fl[q][2]), true)
		fm.surface_set_material(0, ExploreShaders.material("flower", {"reach": 400.0, "glow": float(fl[q][4]), "centre": down}))
		_field_mm(fm, fbuf[q], 20, into)


func _field_mm(m: Mesh, buf: PackedFloat32Array, per: int, into: Node) -> void:
	if buf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = per == 20
	mm.mesh = m
	mm.instance_count = buf.size() / per
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(mi)


## Moves the camera back along its angle until both teams stand between the bar above and the shop
func _fit_camera() -> void:
	var pts: Array = []
	for c: Vector2i in [Vector2i(0, 0), Vector2i(Game.BOARD_COLS - 1, 0), Vector2i(0, Game.BOARD_ROWS - 1), Vector2i(Game.BOARD_COLS - 1, Game.BOARD_ROWS - 1)]:
		var w := _spot(c)
		pts.append(w + Vector3(0, 0, 0.5))
		pts.append(w + Vector3(0, 1.9, 0))
	var target := Vector3(0, 0, 2.0)
	var dir := Vector3(0, sin(deg_to_rad(PREP_PITCH)), cos(deg_to_rad(PREP_PITCH)))
	# (fit, then move the aim so that everything sits in the middle of the free area, and fit again)
	var area := _fit_area()
	var hi := 90.0
	for pass_i in 4:
		var lo := 4.0
		hi = 90.0
		for i in 24:
			var mid := (lo + hi) * 0.5
			cam3.position = target + dir * mid
			cam3.look_at(target, Vector3.UP)
			if _fits(pts):
				hi = mid
			else:
				lo = mid
		cam3.position = target + dir * hi
		cam3.look_at(target, Vector3.UP)
		var y0 := INF
		var y1 := -INF
		for w: Vector3 in pts:
			var q := _proj(w)
			y0 = minf(y0, q.y)
			y1 = maxf(y1, q.y)
		var off := (y0 + y1) * 0.5 - area.get_center().y      # pixels, + = content too low
		var ppm := _scale_w(target)
		target.z += off / maxf(ppm, 1.0) / sin(deg_to_rad(PREP_PITCH))
	cam3.position = target + dir * hi
	cam3.look_at(target, Vector3.UP)


func _fit_area() -> Rect2:
	return Rect2(6, 74, 1268, SHOP_TOP - 74.0 - 30.0)


func _fits(pts: Array) -> bool:
	var area := _fit_area()
	for w: Vector3 in pts:
		if cam3.is_position_behind(w):
			return false
		if not area.has_point(_proj(w)):
			return false
	return true


## 3D point -> screen (interface coordinates 1280 x 720)
func _proj(w: Vector3) -> Vector2:
	return cam3.unproject_position(w) * Vector2(1280, 720) / Vector2(vp.size)


## Pixels per metre on the screen at a floor point (things further back are drawn smaller)
func _scale_w(w: Vector3) -> float:
	return (_proj(w + Vector3(0.5, 0, 0)) - _proj(w - Vector3(0.5, 0, 0))).length()


## Where on the floor the mouse points (y = 0), or a far point
func _floor_at(screen: Vector2) -> Vector3:
	var q := screen * Vector2(vp.size) / Vector2(1280, 720)
	var o := cam3.project_ray_origin(q)
	var d := cam3.project_ray_normal(q)
	if d.y > -0.0001:
		return Vector3(9999, 0, 9999)
	return o + d * (-o.y / d.y)


# ================================================================== the 3D presentation
## Every creature on the field this frame: models placed, turned, walking or idle
func _update_actors(delta: float) -> void:
	shown3d.clear()
	if actors == null:
		return
	if arena != null:                # (ArenaView has put everybody where they are)
		actors.end_frame(delta)
		return
	var away := Vector3(0, 0, -1)       # (your team looks up the field, the others down)
	for w in wave:
		_put(w[0], _spot(w[1]), -away, 1, 0.0, delta)
	for id in board:
		if drag_u != null and drag_u["id"] == id:
			continue
		var u: Variant = _unit_by_id(id)
		if u != null:
			_put(u, _spot(board[id]), away, 0, 0.0, delta)
	actors.end_frame(delta)


func _put(u: Dictionary, at: Vector3, face_dir: Vector3, team: int, spd: float, delta: float) -> void:
	if actors.place(u, at, at + face_dir, team, spd, at + face_dir * 6.0 + Vector3(0, 0.6, 0), delta):
		shown3d[u["id"]] = true


# ================================================================== the battlefield's look
## The weather and time of day of this combat on the 3D field: light, sky, fog and particles
func _field_look() -> void:
	if env3 == null or base_look.is_empty():
		return
	var time := str(field.get("time", "day"))
	var weather := str(field.get("weather", "clear"))
	var sun_e: float = base_look["sun_e"]
	var sun_c: Color = base_look["sun_c"]
	var amb_e: float = base_look["amb_e"]
	var amb_c: Color = base_look["amb_c"]
	var top: Color = base_look["top"]
	var hor: Color = base_look["hor"]
	var fog: float = base_look["fog"]
	match time:
		"dusk":
			sun_e *= 0.75
			sun_c = sun_c.lerp(Color("#ffa060"), 0.55)
			amb_c = amb_c.lerp(Color("#c08070"), 0.35)
			top = top.lerp(Color("#3a3060"), 0.5)
			hor = hor.lerp(Color("#ff9a60"), 0.55)
		"night":
			sun_e *= 0.28
			sun_c = Color("#9fb4ff")
			amb_e *= 0.55
			amb_c = amb_c.lerp(Color("#4a5a9a"), 0.6)
			top = Color("#070a1c")
			hor = hor.lerp(Color("#1a2246"), 0.8)
	match weather:
		"storm":
			sun_e *= 0.5
			amb_e *= 0.8
			top = top.lerp(Color("#22252e"), 0.6)
			hor = hor.lerp(Color("#555a66"), 0.5)
			fog *= 1.2
		"rain":
			sun_e *= 0.65
			top = top.lerp(Color("#3a404c"), 0.45)
			hor = hor.lerp(Color("#7a8290"), 0.4)
			fog *= 1.1
		"snow":
			sun_e *= 0.8
			hor = hor.lerp(Color("#e8f0ff"), 0.4)
			fog *= 1.1
		"fog":
			fog *= 1.15
		"dust":
			hor = hor.lerp(Color("#c8a878"), 0.5)
			fog *= 1.3
		"heat", "solar":
			sun_c = sun_c.lerp(Color("#ffb070"), 0.3)
			hor = hor.lerp(Color("#ffa050"), 0.3)
	# (Dec 24) the light is only tinted, never coloured; it never gets really dark
	sun3.light_energy = sun_e
	sun3.light_color = _grey(sun_c, 0.45)
	env3.ambient_light_energy = amb_e
	env3.ambient_light_color = _grey(amb_c, 0.40)
	# (Jan 1: less light from everywhere and more from the sun - the ground looked pale and flat)
	if time == "day":
		env3.ambient_light_energy *= 0.66
		sun3.light_energy *= 1.12
	# (never so dark that you cannot see who stands there, also at night and in a storm)
	sun3.light_energy = maxf(sun3.light_energy, 0.62)
	var lum := maxf(env3.ambient_light_color.srgb_to_linear().get_luminance(), 0.04)
	env3.ambient_light_energy = maxf(env3.ambient_light_energy, 0.125 / lum)
	sky3.sky_top_color = top
	sky3.sky_horizon_color = hor
	env3.fog_density = fog * 0.45
	env3.fog_light_color = hor
	# particles over the board
	if weather_fx != null and is_instance_valid(weather_fx):
		weather_fx.queue_free()
	weather_fx = null
	var kind := ""
	match weather:
		"storm", "rain":
			kind = "rain"
		"snow":
			kind = "snow"
		"heat", "solar":
			kind = "embers"
		"dust":
			kind = "dust"
	if kind == "":
		return
	var p := CPUParticles3D.new()
	p.amount = 420 if kind == "rain" else 260
	p.lifetime = 1.4 if kind == "rain" else 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(17, 0.5, 17)
	p.position = Vector3(0, 11 if kind != "embers" else 0.3, 0)
	p.local_coords = true
	var mesh := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if kind != "rain" else BaseMaterial3D.BILLBOARD_FIXED_Y
	match kind:
		"rain":
			mesh.size = Vector2(0.03, 0.5)
			mat.albedo_color = Color(0.75, 0.82, 1.0, 0.45)
			p.direction = Vector3(0.15, -1, 0)
			p.spread = 4.0
			p.initial_velocity_min = 14.0
			p.initial_velocity_max = 17.0
			p.gravity = Vector3(0, -6, 0)
		"snow":
			mesh.size = Vector2(0.09, 0.09)
			mat.albedo_color = Color(1, 1, 1, 0.85)
			p.direction = Vector3(0.2, -1, 0)
			p.spread = 25.0
			p.initial_velocity_min = 1.2
			p.initial_velocity_max = 2.2
			p.gravity = Vector3(0, -0.6, 0)
		"embers":
			mesh.size = Vector2(0.07, 0.07)
			mat.albedo_color = Color(1.0, 0.55, 0.15, 0.9)
			p.direction = Vector3(0, 1, 0)
			p.spread = 30.0
			p.initial_velocity_min = 0.6
			p.initial_velocity_max = 1.6
			p.gravity = Vector3(0, 0.25, 0)
		"dust":
			mesh.size = Vector2(0.12, 0.12)
			mat.albedo_color = Color(0.85, 0.72, 0.5, 0.35)
			p.direction = Vector3(1, -0.1, 0)
			p.spread = 20.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 3.5
			p.gravity = Vector3(0, -0.2, 0)
			p.position.y = 3.0
	mesh.material = mat
	p.mesh = mesh
	vp.add_child(p)
	weather_fx = p


## The "? Guide" button (right, under the shop panel): how a battle works - hidden until asked
func _first_guides() -> void:
	if _friendly():
		guide_b = UI.guide_button(self, "Training" if _training() else "A friendly fight", TRAINING if _training() else FRIENDLY_INFO, UI.GOLD, Vector2(1280 - 12 - 132 - 8 - 92, 13), Vector2(920, 150), 340.0)
		return
	var txt: String = HOW % [Game.WIN_ROUNDS, Game.LIVES, Game.PLANETS[planet_n]["name"], int(Game.PREP_TIME)]
	if planet_n == Game.SUN:
		txt += "\n\nThe Sun: the ground burns - creatures without the Sun or Solara element lose health all the time. In the last combat the Umbra Overlord fights itself: at 2/3 of its health it puts on another veil, at 1/3 it falls into a rage."
	guide_b = UI.guide_button(self, "How a battle works", txt, UI.GOLD, Vector2(1280 - 12 - 132 - 8 - 92, 13), Vector2(920, 150), 340.0)


# ================================================================== friendly fights (Dec 30)
const HOW := "Win %d combats before your %d lives are gone, and %s is free.\n\n1. Prepare (%d s): take creatures from the shop and put them on your side of the arena (below). Click one of them: that is the one you will steer.\n\n2. Fight in the arena, every creature for itself:\nW A S D or the arrows: run\nSpace or the left mouse button, held: attack. Your creature aims by itself\nE or the right button: its strength, when the ring is full. Hybrids also fill a gold ring: then E is the hypercharge\nQ steer another one,  F call the others\nRocks stop everything, crates break, nobody sees you in tall grass.\n\n3. A won combat brings battle coins, a lost one costs a life."
const VEILS := "From Mycelia on, the Umbra wear veils. A veil lets almost nothing through - until a creature hits it that carries the element the veil was made against. Then it is torn for a few seconds, for everybody.\n\nWhich element that is stands here, for every combat another one. So you need creatures from every planet; a hybrid can tear the veils of all its elements."
const FRIENDLY_INFO := "One combat against the team a friend has left behind - they do not have to be there.\n\nTake up to five of your creatures (below) and drag them where they shall stand. Drop one on the cards to put it back.\n\nThe weaker team is lifted until both are equally strong. So it does not matter who has played longer: it is decided in the arena. You steer one creature, the others and your friend's whole team think for themselves.\n\nThe first fight against a friend every day makes your friendship grow, and the first win of the day pays shards."


const TRAINING := "Learn to fight here, as often as you like: nothing can be lost.\n\nRun with W A S D or the arrows, and hold Space or the left mouse button to attack. Your creature aims by itself. Three shots, then they fill up again.\n\nEvery hit fills its strength: press E or the right mouse button. A hybrid takes turns with the strengths of its elements, and when its gold ring is full, E sets them all free at once.\n\nWould you rather aim yourself? Esc, then Mouse and keys.\n\nQ steers another creature, F calls the others to you. Nobody sees you in tall grass. Wounds close when nobody hurts you for three seconds."
var guide_b: Control = null


func _friendly() -> bool:
	return not duel.is_empty()


## The training ground on Pebble: like a friendly fight, against a few weak Umbra
func _training() -> bool:
	return str(duel.get("mode", "")) == "practice"


func _stationing() -> bool:
	return str(duel.get("mode", "")) == "station"


func _price(u: Dictionary) -> int:
	return 0 if _friendly() else Game.unit_price(u)


## The cards: all of your creatures that are not on the board, five at a time, the strongest first
func _own_cards() -> void:
	var pool: Array = Game.units.filter(func(u: Dictionary) -> bool: return not _is_owned(u))
	pool.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return Game.unit_value(x) > Game.unit_value(y))
	var pages := maxi(1, ceili(pool.size() / float(Game.SHOP_SIZE)))
	page = posmod(page, pages)
	shop = pool.slice(page * Game.SHOP_SIZE, (page + 1) * Game.SHOP_SIZE)
	place_b.disabled = pages < 2
	_build_cards()


func _next_page() -> void:
	page += 1
	_own_cards()


## The team you had last time stands there already (or your strongest creatures)
func _last_team() -> void:
	var had := false
	var l: Variant = Radio.st().get("team", [])
	if typeof(l) == TYPE_ARRAY:
		for q: Variant in l:
			if typeof(q) != TYPE_ARRAY or q.size() != 3 or board.size() >= places:
				continue
			var u: Variant = null
			for o: Dictionary in Game.units:
				if int(o["id"]) == int(q[0]):
					u = o
			var c := Vector2i(clampi(int(q[1]), 0, Game.BOARD_COLS - 1), clampi(int(q[2]), Game.BOARD_ROWS / 2, Game.BOARD_ROWS - 1))
			if u != null and not _is_owned(u) and not _cell_taken(c):
				owned.append(u)
				board[u["id"]] = c
				had = true
	if had:
		return
	var pool: Array = Game.units.duplicate()
	pool.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return Game.unit_value(x) > Game.unit_value(y))
	for u2: Dictionary in pool.slice(0, places):
		owned.append(u2)
		board[u2["id"]] = _free_cell_for(u2)


func _keep_team() -> void:
	var l: Array = []
	for id: int in board:
		l.append([id, board[id].x, board[id].y])
	Radio.st()["team"] = l
	Game.save_game()


## The friend's team on the other half of the board; the weather is the same for both of you all day
func _friend_wave() -> void:
	if _training():
		wave = Game.training_wave(board.size())
		field = {"weather": "clear", "wname": "Clear sky", "time": "day"}
		CrewBank.wish(wave.map(func(w: Array) -> Dictionary: return w[0]))
		_field_look()
		_next_arena()
		return
	wave = duel.get("army", [])
	var a := str(Game.online.get("code", ""))
	var b := str(duel.get("code", ""))
	field_rng.seed = hash(Time.get_date_string_from_system(true) + (a + b if a < b else b + a))
	field = BattleField.roll(planet_n, field_rng)
	CrewBank.wish(wave.map(func(w: Array) -> Dictionary: return w[0]))
	_field_look()
	_next_arena()


## Lifts the weaker team until both are worth the same. (Copies: your own creatures stay as they are)
func _even(mine: Array) -> void:
	for l: Array in [mine, wave]:
		for w: Array in l:
			w[0] = (w[0] as Dictionary).duplicate()
			w[0].erase("boost")
			w[0]["gear"] = ""             # (armour stays in the ship: it would not be an even fight)
	var va := 0.0
	var vb := 0.0
	for w2: Array in mine:
		va += Game.unit_value(w2[0])
	for w3: Array in wave:
		vb += Game.unit_value(w3[0])
	if va <= 0.0 or vb <= 0.0:
		return
	var weak: Array = mine if va < vb else wave
	for w4: Array in weak:
		w4[0]["boost"] = clampf(maxf(va, vb) / minf(va, vb), 1.0, 40.0)


func _refresh_friendly() -> void:
	round_l.text = "Nothing can be lost here. Click the creature you want to steer, then Fight now!" if _training() else "Your friends fight against this team while you are away" if _stationing() else "You against %s  ·  the weaker team is lifted: an even fight" % duel["name"]
	places_l.text = "Team %d/%d" % [_board_count(), places]
	place_b.text = "More  ›"
	fight_b.disabled = phase != "prep"
	if phase != "over" and not _stationing():
		wave_l.text = "%s  ·  %d creature%s" % ["Training team" if _training() else str(duel["name"]), wave.size(), "" if wave.size() == 1 else "s"]
	else:
		wave_l.text = ""
	_own_cards()
	_update_side()


## "Leave them here": the team goes to the server
func _station() -> void:
	_keep_team()
	fight_b.disabled = true
	_banner("Sending your team...", Retro.STEEL)
	var l: Array = []
	for id: int in board:
		l.append([_unit_by_id(id), board[id]])
	Radio.me.leave_team(l, func(d: Dictionary) -> void:
		if not is_inside_tree():
			return
		fight_b.disabled = false
		if d.has("error"):
			_banner(str(d["text"]), Retro.RED)
			return
		Snd.ui("stamp")
		_banner("Your team is ready for your friends", SIGN_GREEN)
		get_tree().create_timer(1.4).timeout.connect(func() -> void:
			if is_inside_tree() and main.screen == self:
				main.show_friends()))


func _finish_duel(won: bool) -> void:
	phase = "over"
	_close_info()
	_show_detail(null)
	Snd.music("orbit", 3.0)
	Snd.sting("victory" if won else "defeat")
	_refresh()
	shop_panel.visible = false
	(side_box.get_parent() as Control).visible = false
	(detail.get_parent().get_parent() as Control).visible = false
	var p := UI.panel(UI.GOLD if won else UI.RED)
	p.custom_minimum_size = Vector2(560, 0)
	p.position = Vector2(360, 230)
	p.modulate.a = 0.0
	add_child(p)
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.5).set_delay(0.6)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	if _training():
		_training_over(vb, won)
		return
	var h := UI.label("You won!" if won else "%s's team held its ground" % duel["name"], 34, UI.GOLD if won else UI.TEXT)
	vb.add_child(h)
	vb.add_child(UI.caption("ПОБЕДА  ·  ТОВАРИЩЕСКИЙ БОЙ" if won else "ТОВАРИЩЕСКИЙ БОЙ", UI.SOFT))
	var say := UI.wrap_label("Calling %s..." % duel["name"], 17, UI.TEXT, 526)
	vb.add_child(say)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var again := UI.primary("Fight again", UI.GOLD, Vector2(168, 48), 17)
	again.pressed.connect(func() -> void: main.show_duel(str(duel["code"])))
	row.add_child(again)
	var fr := UI.button("Friends", UI.CYAN, Vector2(168, 48), 17)
	fr.pressed.connect(func() -> void: main.show_friends())
	row.add_child(fr)
	var mp := UI.button("Galaxy map", UI.CYAN, Vector2(168, 48), 17)
	mp.pressed.connect(func() -> void: main.show_map())
	row.add_child(mp)
	Radio.me.fought(str(duel["code"]), won, func(pay: int, first: bool, d: Dictionary) -> void:
		if not is_instance_valid(say):
			return
		if d.has("error"):
			say.text = "The radio is silent: this fight was just for fun."
			return
		var l: Array = []
		if first:
			l.append("Your friendship has grown (first fight today).")
		if pay > 0:
			l.append("+%d shards for the first win today." % pay)
		say.text = "  ".join(l) if not l.is_empty() else ("%s will hear about it." % duel["name"] if won else "Try other places or another team.")
		if pay > 0:
			Snd.ui("shard"))


func _training_over(vb: VBoxContainer, won: bool) -> void:
	vb.add_child(UI.label("Well fought!" if won else "Not yet - try again", 34, UI.GOLD if won else UI.TEXT))
	vb.add_child(UI.caption("УЧЕБНЫЙ БОЙ", UI.SOFT))
	var pay := 0
	if won and not Game.trained:
		pay = Game.TRAINING_SHARDS
		Game.trained = true
		Game.shards += pay
		Snd.ui("shard")
		Game.save_game()
	Orders.event("trained", {})
	vb.add_child(UI.wrap_label(("+%d shards for your first training fight.\n" % pay if pay > 0 else "") + ("The Umbra wait on %s. More elements, more strength: catch animals, fuse them, breed hybrids." % Game.planet(mini(Game.conquered + 1, Game.SUN))["name"] if won else "Keep your distance, hide behind the crates while your shots fill up, and let your wounds close before you go on."), 17, UI.TEXT, 526))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var again := UI.primary("Fight again", UI.GOLD, Vector2(168, 48), 17)
	again.pressed.connect(func() -> void: main.show_training())
	row.add_child(again)
	var mp := UI.button("Galaxy map", UI.CYAN, Vector2(168, 48), 17)
	mp.pressed.connect(func() -> void: main.show_map())
	row.add_child(mp)
