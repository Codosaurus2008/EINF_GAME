class_name BattleScreen
extends Control
## Battle for planet `planet_n`. A battle is several combats (rounds):
## 1. Prepare (30 s): buy creatures in the shop below, buy more places, drag them onto your
##    half of the hex board. You can already see the enemy wave.
## 2. Fight: the creatures walk from hex to hex and fight on their own.
## 3. Win a combat: coins (more after every win). Lose: one life is gone.
## Win WIN_ROUNDS combats before your lives run out and the planet is free.

const S := 28.0                       # hex radius in pixels
const ORIGIN := Vector2(458, 64)      # centre of hex (0, 0): the board is centred on the screen
const BENCH_Y := 462.0
const BENCH_STEP := 62.0              # bench slots are centred under the board
const SHOP_TOP := 574.0               # (about) the top of the shop, always shown at the bottom
const CARD_SIZE := Vector2(192, 100)   # every shop card has exactly this size (also "sold" ones)
const SIDE_W := 132.0                 # width of the coins / seats / lock column of the shop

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
var speed := 1.0
var owned: Array = []          # creatures bought in this battle
var board: Dictionary = {}     # unit id -> Vector2i cell
var bench: Array = []          # BENCH_SIZE slots: unit Dictionary or null
var shop: Array = []           # SHOP_SIZE slots: unit Dictionary or null (bought)
var wave: Array = []           # [unit, Vector2i cell] pairs
var sim: BattleSim = null
var fx: Array = []
var merc_id := -1
# the 3D presentation: real creatures on the 3D field (BattleActors), 3D effects (BattleFX), and
# the attack timeline: wind-up -> the shot leaves the weapon -> it lands -> only then the damage
# shows (number, health bar, flinch, defeat). The combat rules (BattleSim) are not touched.
static var use_3d := true
var actors: BattleActors = null
var bfx: BattleFX = null
var shown3d := {}               # unit id -> drawn as a 3D model this frame
var present: Array = []         # attacks waiting to land: {fire, src, tgt, el, ranged, events, fired, t0}
var pending := {}               # fighter idx -> damage that has happened but not landed yet
var death_shown := {}           # fighter idx -> its defeat has been shown
var pclock := 0.0
var end_wait := 0.0

# dragging
var drag_u: Variant = null
var hover_u: Variant = null
var info_pop: Control = null   # right-click window with the strengths

# interface
var round_l: Label
var timer_l: Label
var coins_l: Label
var places_l: Label
var place_b: Button
var fight_b: Button
var speed_b: Button
var lock_b: Button
var wave_l: Label
var detail: VBoxContainer
var banner_l: Label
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
	var tl := UI.label("Battle for %s" % pl["name"] if not _friendly() else ("Friendly fight" if duel["mode"] == "fight" else "Your team for friends"), 18, Color(pl["accent"]).lerp(UI.TEXT, 0.4))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(tl)
	trow.add_child(UI.info_button("A friendly fight", FRIENDLY_INFO, UI.GOLD) if _friendly() else UI.info_button("How a battle works", "A battle is several combats (rounds). Win %d combats before your %d lives are gone and %s is free.\n\n1. Prepare (%d s): buy creatures in the shop, drag them onto your (left, blue) half of the board. The bench in front holds extra creatures - they do not fight.\n2. Fight: the creatures walk and fight on their own. \"Fight now!\" starts early, \"Speed\" makes it faster.\n3. A won combat gives battle coins (more after every win). A lost one costs a life.\n\nMenu: symbols, give up." % [Game.WIN_ROUNDS, Game.LIVES, pl["name"], int(Game.PREP_TIME)], Color(pl["accent"]).lerp(UI.GOLD, 0.5)))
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
	speed_b = UI.button("Speed 1x", UI.CYAN, Vector2(70, 38), 13)
	speed_b.pressed.connect(_toggle_speed)
	row.add_child(speed_b)
	speed_b.visible = not _stationing()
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
	var quit := UI.button("Give up" if not _friendly() else "Back to your friends", UI.RED.lerp(UI.GREY, 0.4), Vector2(260, 36), 14)
	quit.pressed.connect(func(): main.show_map() if not _friendly() else main.show_friends())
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
	wrow.add_child(UI.info_button("A friend's team", FRIENDLY_INFO, UI.RED) if _friendly() else UI.info_button("The Umbra wave", "The enemies of this combat stand on the right half of the board: how many there are and their level.\n\nPoint at any creature (yours or theirs) to see it in this panel: name, level, health (HP), attack (ATK), range and its strengths.\n\nRight-click a creature for a window that explains each of its strengths.", UI.RED.lightened(0.2)))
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


## The left panel: team bonuses (from the creatures on the board) and the forecast
func _update_side() -> void:
	if side_box == null:
		return
	for c in side_box.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	side_box.add_child(head)
	var hl := UI.label("Team bonuses", 15, UI.CYAN)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	head.add_child(UI.info_button("Team bonuses", "Put 2 creatures of the same element on the board and all of them get that element's bonus; with 4 it is twice as strong. A hybrid counts for each of its elements.\n\nOnly creatures on the board count, not the bench." , UI.CYAN))
	var units: Array = []
	for id in board:
		var u: Variant = _unit_by_id(id)
		if u != null:
			units.append(u)
	var syn := BattleField.synergies(units)
	if syn.is_empty():
		side_box.add_child(UI.label("Place creatures on the board", 12, UI.SOFT))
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
		l.tooltip_text = "%s (%d on the board): %s" % [sy["name"], c, sy["desc"]]
		row.add_child(l)
	if not almost.is_empty():
		side_box.add_child(UI.wrap_label("One more of these for a bonus: " + ", ".join(almost), 12, UI.SOFT, 280))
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


func _toggle_menu() -> void:
	menu_box.visible = not menu_box.visible




## Small info box (right side). Right-click a creature for its strengths.
func _show_detail(u) -> void:
	for c in detail.get_children():
		c.queue_free()
	if u == null:
		return
	var st := Game.unit_stats(u)
	var who := str(duel.get("name", "")) if _friendly() and int(u["id"]) < 0 else "Umbra" if u["id"] < 0 and not u.get("merc", false) else ("volunteer" if u.get("merc", false) else "yours")
	var nm := UI.label("%s  ·  %s" % [u["name"], who], 14, UI.RED.lightened(0.3) if int(u["id"]) < 0 and not u.get("merc", false) else UI.TEXT)
	nm.clip_text = true
	nm.custom_minimum_size = Vector2(230, 0)
	detail.add_child(nm)
	detail.add_child(UI.label("Lv %d   HP %d   ATK %d   Range %d" % [Game.level(u), st["hp"], st["atk"], maxi(1, int(round(st["range"])))], 12, UI.GOLD))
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
	vb.add_child(UI.label("Level %d = tier %s: strengths x%.1f" % [Game.level(u), Game.tier_name(Game.level(u)), Game.TIER_MULT[Game.tier(Game.level(u)) - 1]], 13, UI.SOFT))
	for s in u["strengths"]:
		vb.add_child(UI.strength_line(s, 34.0, 300.0))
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


func _toggle_speed() -> void:
	speed = 2.0 if speed == 1.0 else (4.0 if speed == 2.0 else 1.0)
	speed_b.text = "Speed %dx" % int(speed)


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
	crow.add_child(UI.info_button("The shop", "Buy creatures for this battle with battle coins: your own creatures (\"yours\") and volunteers from freed planets. Price = number of elements x tier.\n\nA bought creature goes to a free seat on the board, else to the bench. Seats: how many creatures may fight - \"+Seat\" buys one more.\n\nThe shop shows new creatures every round; the lock keeps the same ones for the next round.\n\nSell: drag one of your creatures onto the shop - you get its price back.", UI.CYAN))
	places_l = UI.label("", 13, UI.TEXT)
	places_l.clip_text = true
	places_l.custom_minimum_size = Vector2(SIDE_W, 0)
	side.add_child(places_l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	side.add_child(row)
	place_b = UI.button("Seat", UI.GREEN, Vector2(SIDE_W - 40, 30), 12)
	place_b.clip_text = true
	place_b.pressed.connect(func() -> void: _buy_place() if not _friendly() else _next_page())
	row.add_child(place_b)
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


## Your own creatures you have not bought yet, plus volunteers from freed planets
func _roll_shop() -> void:
	if _friendly():
		_own_cards()
		return
	var pool: Array = []
	for u in Game.units:
		if not _is_owned(u):
			pool.append(u)
	# the 2 strongest creatures you have not bought are always offered, the rest is random
	pool.sort_custom(func(x, y): return Game.unit_value(x) > Game.unit_value(y))
	var rest: Array = pool.slice(2)
	rest.shuffle()
	pool = pool.slice(0, 2) + rest
	var own_count := mini(pool.size(), randi_range(3, 4))
	shop.clear()
	for i in own_count:
		shop.append(pool[i])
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
		var ll := UI.label("Lv %d%s" % [int(u.get("lvl", 1)), "  ·  yours" if int(u["id"]) >= 0 else ""], 12, UI.INK_RED)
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
	var rng: float = Game.unit_stats(u)["range"]
	var rows: Array = [4, 5, 6, 7] if rng <= 1.5 else [7, 6, 5, 4]
	var order := [3, 4, 2, 5, 1, 6, 0, 7]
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


## Hex units on the board -> screen (projected from the 3D floor)
func _px(p: Vector2) -> Vector2:
	return _proj(_world(p))


func _cell_px(cell: Vector2i) -> Vector2:
	return _px(Hex.center(cell))


func _bench_px(i: int) -> Vector2:
	return _proj(_bench_world(i))


func _cell_at(p: Vector2) -> Vector2i:
	var w := _floor_at(p)
	var hp := _hex_of(w)
	var best := Vector2i(-1, -1)
	var bd := 0.9
	for y in Game.BOARD_ROWS:
		for x in Game.BOARD_COLS:
			var c := Vector2i(x, y)
			var d := Hex.center(c).distance_to(hp)
			if d < bd:
				bd = d
				best = c
	return best


func _bench_at(p: Vector2) -> int:
	var w := _floor_at(p)
	for i in Game.BENCH_SIZE:
		var bw := _bench_world(i)
		if Vector2(w.x, w.z).distance_to(Vector2(bw.x, bw.z)) < 0.95:
			return i
	return -1


func _unit_at(p: Vector2) -> Variant:
	if sim != null and phase != "prep":
		for f in sim.fighters:
			if f["alive"] and _bp(f["pos"]).distance_to(p) < S * 0.85 * _k(f["pos"]):
				return f["u"]
	var cell := _cell_at(p)
	if cell.x >= 0:
		for id in board:
			if board[id] == cell:
				return _unit_by_id(id)
		if phase == "prep":
			for w in wave:
				if w[1] == cell:
					return w[0]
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


func _radius(u: Dictionary) -> float:
	return minf(Art.unit_radius(u, 19.0), 25.0)


# ================================================================== rounds
func _new_wave() -> void:
	if _friendly():
		_friend_wave()
		return
	wave = Game.enemy_wave(planet_n, wins + 1)
	field = BattleField.roll(planet_n, field_rng)
	CrewBank.wish(wave.map(func(w: Array) -> Dictionary: return w[0]))
	_field_look()
	if planet_n == Game.SUN and wins + 1 >= Game.WIN_ROUNDS:
		Snd.music("boss", 2.0)
		_banner("The last battle: the Umbra Overlord itself!", Retro.ORANGE)


func _start_fight() -> void:
	if phase != "prep":
		return
	_drop_drag()
	if _friendly() and board.is_empty():
		_banner("Take a creature first", Retro.RED)
		return
	if _stationing():
		_station()
		return
	phase = "fight"
	Snd.ui("round_go", 0.7)
	var mine := []
	for id in board:
		mine.append([_unit_by_id(id), board[id]])
	if _friendly():
		_keep_team()
		_even(mine)
	sim = BattleSim.new()
	sim.setup(mine, wave, field)
	fx.clear()
	_reset_presentation()
	_refresh()


func _end_fight() -> void:
	if _friendly():
		_finish_duel()
		return
	var text := ""
	if sim.winner == 0:
		var reward := Game.win_reward(wins)
		wins += 1
		Orders.event("combat", {})
		coins += reward
		text = "Round won!  +%d coins" % reward
	else:
		losses += 1
		var small := Game.LOSS_REWARD * Game.coin_scale()
		coins += small
		text = "Round lost...  one life gone (+%d coin%s)" % [small, "" if small == 1 else "s"]
	# (those who are still standing cheer)
	for f: Dictionary in sim.fighters:
		if f["alive"] and int(f["team"]) == sim.winner and actors != null:
			actors.act(f["u"], "special")
	if wins >= Game.WIN_ROUNDS or losses >= Game.LIVES:
		_finish_battle()
		return
	phase = "result"
	result_t = 2.5
	Snd.ui("round_win" if sim.winner == 0 else "round_lose", 0.8)
	_banner(text, SIGN_GREEN if sim.winner == 0 else Retro.RED)
	_refresh()


func _next_round() -> void:
	round_no += 1
	phase = "prep"
	timer = Game.PREP_TIME
	_flush_presentation()
	sim = null
	fx.clear()
	_reset_presentation()
	if locked:
		_build_cards()
	else:
		_roll_shop()
	banner_l.text = ""
	_new_wave()
	board3.set_darkness(clampf(1.0 - 0.8 * wins / float(Game.WIN_ROUNDS), 0.1, 1.0))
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
	Game.add_reward(reward)
	var lines: Array = []        # progress lines: [text, colour]
	if victory:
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
	else:
		_banner("Defeat on %s" % pl["name"], Retro.RED)
		lines.append(["Tip: choose your team and placement more carefully, or hybreed stronger creatures.", UI.SOFT])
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
	var title := UI.label(("%s IS FREE" % str(pl["name"]).to_upper()) if victory else ("%s stays dark" % pl["name"]), 64, UI.TEXT)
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
	if victory and planet_n == Game.SUN:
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
	places_l.text = "Seats %d / %d" % [_board_count(), places]
	var cost := Game.place_cost(places)
	if places >= Game.MAX_PLACES:
		place_b.text = "All seats"
		place_b.disabled = true
	else:
		place_b.text = "+Seat  %d" % cost
		place_b.disabled = phase != "prep" or coins < cost
	fight_b.disabled = phase != "prep"
	UI.set_icon(lock_b, "lock" if locked else "unlock", UI.GOLD if locked else UI.CYAN)
	lock_b.tooltip_text = "Shop locked: same creatures next round (click to unlock)" if locked else "Lock the shop: keep these creatures for the next round"
	if phase != "over":
		wave_l.text = "Umbra wave %d   ·   %d x Lv %d" % [wins + 1, wave.size(), Game.level(wave[0][0]) if wave.size() > 0 else 1]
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
			timer -= delta
			timer_l.text = "Prepare: %d s" % int(ceil(maxf(timer, 0.0)))
			timer_l.add_theme_color_override("font_color", UI.RED if timer < 8.0 else UI.CYAN)
			if timer <= 0.0:
				_start_fight()
		"fight":
			timer_l.text = "Fighting... %d s" % int(sim.time)
			var left := delta * speed
			while left > 0.0 and sim.winner == -1:
				var dt: float = minf(left, 0.05)
				sim.step(dt)
				left -= dt
			_take_events()
			if sim.winner != -1:
				# the last blows still fly: the round ends when they have landed (at most 1.5 s)
				end_wait += delta
				if present.is_empty() or end_wait > 1.5 or not use_3d:
					_flush_presentation()
					_end_fight()
		"result":
			result_t -= delta
			timer_l.text = "Next round..."
			if result_t <= 0.0:
				_next_round()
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
	for e in fx:
		e["life"] -= delta
	fx = fx.filter(func(e): return e["life"] > 0.0)
	if use_3d:
		_run_presentation(delta)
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
			Snd.ui("pick", 0.7)
	elif drag_u != null:
		_drop(mb.position)


func _drop_drag() -> void:
	drag_u = null


## Drop a dragged creature on a hex, a bench slot, or the shop (= sell)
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


## Turns simulation events into short visual effects
func _take_events() -> void:
	if use_3d:
		_take_events_3d()
		return
	for e in sim.events:
		var v: Dictionary = e.duplicate()
		if e["type"] == "phase":
			_banner(str(e["text"]), Retro.ORANGE)
			continue
		match e["type"]:
			"shot", "zap":
				v["life"] = 0.18
			"dmg", "heal", "text":
				v["life"] = 0.8
				v["off"] = Vector2(randf_range(-10, 10), 0)
			_:
				v["life"] = 0.45
		v["max"] = v["life"]
		fx.append(v)
	sim.events.clear()
	if fx.size() > 160:
		fx = fx.slice(fx.size() - 160)


# ================================================================== drawing (over the 3D view)
func _draw_layer() -> void:
	var font := UI.font()
	var ec := _cell_px(Vector2i(0, 1))
	if banner_l.text == "":
		_text(font, ec + Vector2(-100, -62 * _k(Hex.center(Vector2i(0, 1)))), "the Umbra" if not _friendly() else ("" if _stationing() else str(duel["name"]) + "'s team"), 200, 14, Color(UI.RED).lightened(0.3))
	var mc := _cell_px(Vector2i(0, Game.BOARD_ROWS - 2))
	if banner_l.text == "":
		_text(font, mc + Vector2(-100, -62 * _k(Hex.center(Vector2i(0, Game.BOARD_ROWS - 2)))), "your crew", 200, 14, Color(UI.CYAN).lightened(0.3))
	# the hex under a dragged creature lights up (on the 3D floor)
	var drag_cell := Vector2i(-1, -1)
	if drag_u != null:
		drag_cell = _cell_at(get_local_mouse_position())
		if drag_cell.y < Game.BOARD_ROWS / 2:
			drag_cell = Vector2i(-1, -1)
	_light_cell(drag_cell)
	# bench label
	var b0 := _bench_px(0)
	if _friendly():
		pass
	else:
		_text(font, b0 + Vector2(-210, -8), "BENCH", 150, 15, UI.SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(font, b0 + Vector2(-210, 10), "does not fight", 150, 11, Color(UI.SOFT, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)

	if phase == "prep" or sim == null:
		_draw_prep()
	else:
		_draw_fight(font)
	for i in bench.size():
		var u: Variant = bench[i]
		if u != null and (drag_u == null or drag_u["id"] != u["id"]) and not shown3d.has(u["id"]):
			_unit_on(u, _bench_px(i), _scale_w(_bench_world(i)) / S, 0, 1.0)
	_draw_fx(font)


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
	Art.draw_unit(top_layer, drag_u, m, _radius(drag_u), 0, t, 1.0)


func _text(font: Font, at: Vector2, txt: String, width: float, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	layer.draw_string_outline(font, at, txt, align, width, UI.fs(size), 5, Color(0, 0, 0, 0.85))
	layer.draw_string(font, at, txt, align, width, UI.fs(size), col)


## A creature standing on the floor at screen point `foot`, k = its size factor there
func _unit_on(u: Dictionary, foot: Vector2, k: float, team: int, facing: float, pose := "") -> float:
	var r := _radius(u) * k
	Art.draw_unit(layer, u, foot - Vector2(0, r * 0.95), r, team, t, facing, pose, true, use_3d and actors != null)
	return r


## Where a dragged creature can be dropped to sell it: the shop
func _sell_zone() -> Rect2:
	return shop_panel.get_global_rect() if shop_panel else Rect2(12, SHOP_TOP, 1256, 140)


func _draw_prep() -> void:
	var items: Array = []
	for w in wave:
		items.append([w[0], w[1], 1, -1.0])
	for id in board:
		if drag_u != null and drag_u["id"] == id:
			continue
		var u: Variant = _unit_by_id(id)
		if u != null:
			items.append([u, board[id], 0, 1.0])
	# back to front
	items.sort_custom(func(a, b): return Hex.center(a[1]).x < Hex.center(b[1]).x)
	for it: Array in items:
		var cell: Vector2i = it[1]
		if shown3d.has(it[0]["id"]):
			continue
		_unit_on(it[0], _cell_px(cell), _k(Hex.center(cell)), int(it[2]), float(it[3]))


func _draw_fight(font: Font) -> void:
	var list: Array = sim.fighters.duplicate()
	list.sort_custom(func(a, b): return a["pos"].x < b["pos"].x)
	for f in list:
		if shown3d.has(f["u"]["id"]):
			if f["alive"] or not death_shown.get(int(f["idx"]), false):
				_bar3(f)
			continue
		if not f["alive"]:
			continue
		var k := _k(f["pos"])
		# (looking left or right on the screen: towards its target, else towards the enemy side)
		var facing := 1.0 if f["team"] == 0 else -1.0
		if f["target"] >= 0:
			var tx: float = _px(sim.fighters[f["target"]]["pos"]).x
			if absf(tx - _px(f["pos"]).x) > 2.0:
				facing = signf(tx - _px(f["pos"]).x)
		var foot := _px(f["pos"])
		if f["lunge"] > 0.0 and f["target"] >= 0:
			var tgt: Dictionary = sim.fighters[f["target"]]
			foot += (_px(tgt["pos"]) - foot).normalized() * 6.0 * k
		var pose := "idle"
		if f["lunge"] > 0.0:
			pose = "attack"
		elif f["flash"] > 0.0:
			pose = "hurt"
		elif f["moving"]:
			pose = "walk"
		var r := _unit_on(f["u"], foot, k, f["team"], facing, pose)
		var p := foot - Vector2(0, r * 0.95)
		if f["flash"] > 0.0:
			layer.draw_circle(p, r, Color(1, 1, 1, 0.45))
		if f["slow_t"] > 0.0:
			layer.draw_arc(p, r + 3, 0, TAU, 24, Color("#9fdcff", 0.8), 2.0, true)
		if f["root_t"] > 0.0:
			layer.draw_arc(p + Vector2(0, r * 0.8), r * 0.9, 0, PI, 12, Color("#3fae5a"), 3.0, true)
		if not f["dots"].is_empty():
			layer.draw_circle(p + Vector2(r * 0.8, -r * 0.8), 4.0, Color("#9dff6b") if f["dots"][0]["kind"] == "poison" else Color("#ff9a2e"))
		var w := r * 2.0
		var y := p.y - r - 10
		layer.draw_rect(Rect2(p.x - w / 2, y, w, 5), Color(0, 0, 0, 0.6))
		layer.draw_rect(Rect2(p.x - w / 2, y, w * clampf(f["hp"] / f["max_hp"], 0.0, 1.0), 5), UI.GREEN if f["team"] == 0 else UI.RED)
		if f["shield"] > 0.0:
			layer.draw_rect(Rect2(p.x - w / 2, y - 4, w * clampf(f["shield"] / f["max_hp"], 0.0, 1.0), 3), Color("#c9c3ff"))


## Point at a creature's body (above its tile) for shots and numbers
func _bp(pos: Vector2) -> Vector2:
	if use_3d and actors != null:
		return _proj(_world(pos) + Vector3(0, BattleActors.H_BASE * 1.05, 0))
	return _px(pos) - Vector2(0, S * 0.9 * _k(pos))


func _draw_fx(font: Font) -> void:
	for e in fx:
		var k: float = e["life"] / e["max"]
		if use_3d and e["type"] in ["shot", "zap", "burst", "death", "blink"]:
			continue                     # shown in 3D (BattleFX)
		match e["type"]:
			"shot":
				var a := _bp(e["from"])
				var b := _bp(e["to"])
				var col: Color = Game.PLANETS[Game.planet_index(e["species"][e["species"].size() - 1])]["accent"]
				if e["ranged"]:
					var p := a.lerp(b, 1.0 - k)
					layer.draw_line(a.lerp(b, maxf(0.0, 0.8 - k)), p, Color(col, 0.7), 3.0, true)
					layer.draw_circle(p, 5.0, col)
				else:
					layer.draw_arc(b, 14.0 * (1.0 - k) + 6.0, 0, TAU, 16, Color(1, 1, 1, k), 3.0, true)
			"zap":
				var a := _bp(e["from"])
				var b := _bp(e["to"])
				var mid := a.lerp(b, 0.5) + Vector2(randf_range(-8, 8), randf_range(-8, 8))
				layer.draw_polyline(PackedVector2Array([a, mid, b]), Color("#fff36b", k), 3.0, true)
			"burst":
				# a ring on the floor (flattened by the view)
				var c := _px(e["pos"])
				var rr: float = float(e["radius"]) * S * _k(e["pos"]) * (1.0 - k * 0.6)
				layer.draw_set_transform(c, 0.0, Vector2(1.0, 0.55))
				layer.draw_arc(Vector2.ZERO, rr, 0, TAU, 32, Color(e["color"], k), 4.0, true)
				layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"death":
				layer.draw_circle(_bp(e["pos"]), (26.0 * (1.0 - k) + 4.0) * _k(e["pos"]), Color(1, 1, 1, k * 0.6))
			"blink":
				layer.draw_line(_bp(e["from"]), _bp(e["to"]), Color(1, 1, 0.8, k), 4.0, true)
			"dmg", "heal", "text":
				var off: Vector2 = e["off"]
				var p: Vector2 = _bp(e["pos"]) + off + Vector2(0, -30 - (1.0 - k) * 26)
				var txt: String
				var col := Color.WHITE
				if e["type"] == "dmg":
					txt = "%d" % maxi(1, int(round(e["amount"])))
					col = UI.GOLD if e["crit"] else Color.WHITE
				elif e["type"] == "heal":
					txt = "+%d" % int(round(e["amount"]))
					col = UI.GREEN
				else:
					txt = e["text"]
					col = e["color"]
				var fsize := 18 if e["type"] == "dmg" and e["crit"] else 14
				layer.draw_string_outline(font, p - Vector2(40, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, 80, fsize, 5, Color(0, 0, 0, k))
				layer.draw_string(font, p - Vector2(40, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, 80, fsize, Color(col, k))


# ================================================================== the 3D battlefield
## The fight happens on a real floor: a 3D scene (own world) with the ground of the planet you
## are freeing (its colours, rocks and plants around the board, its sky, sun and haze), the hex
## board and the bench lying on it as tiles. A camera looks down at it at an angle. The
## creatures are drawn over it (CreatureSprites) standing on their tiles, smaller further away.
const BOARD_PITCH := 46.0              # camera angle above the floor (degrees)
const BENCH_GAP := 1.6                 # bench row: metres in front of the board
const BENCH_STEP_M := 2.0              # metres between bench tiles

var vp: SubViewport
var cam3: Camera3D
var view3d: TextureRect
var layer: Control                     # the 2D drawing over the 3D view (creatures, bars, effects)
var board3: BattleBoard
var lit_cell := Vector2i(-1, -1)
var bc := Vector2.ZERO                 # board centre (hex units)
var bench_z := 0.0


func _build_3d() -> void:
	var pl: Dictionary = Game.PLANETS[planet_n]
	var pid := str(pl["id"])
	# (Dec 22) the planet's natural colours, a little richer (its "vivid" original was neon)
	var biome: Dictionary = Biomes.get_biome(pid)
	var last := Hex.center(Vector2i(Game.BOARD_COLS - 1, Game.BOARD_ROWS - 1))
	bc = Vector2((last.x + Hex.SQ3 * 0.5) * 0.5, last.y * 0.5)
	bench_z = (last.x + Hex.SQ3 * 0.5) - bc.x + BENCH_GAP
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
	sun.directional_shadow_max_distance = 70.0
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
	# (Dec 22) the board stands on a raised stone arena - the ground lies a step lower
	ground.position.y = -ARENA_H
	vp.add_child(ground)
	# (Dec 24) the arena: slabs of the planet's stone in a frame - your half and the Umbra's
	board3 = BattleBoard.new()
	vp.add_child(board3)
	var cells := []
	for y in Game.BOARD_ROWS:
		for x in Game.BOARD_COLS:
			var c := Vector2i(x, y)
			cells.append([c, _world(Hex.center(c)), y >= Game.BOARD_ROWS / 2])
	var seats := []
	for q in Game.BENCH_SIZE:
		seats.append(_bench_world(q))
	board3.build(pid, Color(pl["accent"]), cells, seats)
	board3.set_darkness(1.0, true)
	_scatter_props(biome, Color(pl["accent"]))
	_battle_meadow(pid)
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


const ARENA_H := 0.35                  # (Dec 22) the arena stands this high over the ground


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
	# (Dec 22) only a hint of the planet: a few plants and rocks behind the arena and far to its
	# sides, never where they could stand in front of the board or hang over it
	while made < 10 and tries < 400:
		tries += 1
		var p := Vector3(rng.randf_range(-26.0, 26.0), -ARENA_H, rng.randf_range(-30.0, bench_z))
		var behind := p.z < -12.5
		var beside := absf(p.x) > 13.0 and p.z < bench_z - 4.0
		if not (behind or beside):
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
func _battle_meadow(pid: String) -> void:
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
	var half := Vector2(9.2, bench_z)
	for i in 5200:
		var p := Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(-34.0, 24.0))
		# never on the arena or the bench
		if absf(p.x) < half.x + 1.6 and p.y > -half.y - 1.2 and p.y < half.y + 2.6:
			continue
		var d := maxf(absf(p.x) - half.x, absf(p.y) - half.y)
		if rng.randf() > exp(-maxf(d, 0.0) * 0.045):
			continue
		var grown := patch.get_noise_2dv(p) * 0.75 + 0.5 >= 1.0 - cover - 0.05
		if not grown and (nd.is_empty() or rng.randf() > 0.10):
			continue
		var a := rng.randf() * TAU
		var tone := clampf(patch.get_noise_2dv(p * 2.3 + Vector2(40, 9)) * 0.9 + 0.5, 0.0, 1.0)
		var c := deep.lerp(light, tone).lerp(dry, maxf(0.0, patch.get_noise_2dv(p * 1.4 + Vector2(7, 70))) * 0.8)
		var b: PackedFloat32Array = bufs[i % 3]
		if grown:
			b.append_array(PackedFloat32Array([cos(a), 0, sin(a), p.x, 0, 1, 0, -ARENA_H, -sin(a), 0, cos(a), p.y, c.r, c.g, c.b, rng.randf_range(0.7, 1.15)]))
			bufs[i % 3] = b
		if not grown or rng.randf() < (0.22 if nd.is_empty() else 0.05):
			var q := int(clampf((patch.get_noise_2dv(p * 0.8 + Vector2(90, 5)) * 0.8 + 0.5) * fl.size(), 0, fl.size() - 1))
			var s := rng.randf_range(1.0, 1.5) * (1.0 if nd.is_empty() else 1.7)
			var fc: Color = Color(fl[q][1]).srgb_to_linear()
			var fb: PackedFloat32Array = fbuf[q]
			fb.append_array(PackedFloat32Array([cos(a) * s, 0, sin(a) * s, p.x + 0.15, 0, s, 0, -ARENA_H, -sin(a) * s, 0, cos(a) * s, p.y + 0.1, 1, 1, 1, 1, fc.r, fc.g, fc.b, 1.0]))
			fbuf[q] = fb
	for i in 3:
		var tm := Meadow.tuft_mesh(rng, 14, 2)
		tm.surface_set_material(0, mat)
		_field_mm(tm, bufs[i], 16)
	for q in fl.size():
		if Minerals.KINDS.has(str(fl[q][0])):
			var kd := str(fl[q][0])
			var cm := Minerals.make(rng, kd, false, float(Meadow.SMALL.get(kd, 0.0)))
			cm.surface_set_material(0, Minerals.material(kd, 400.0, Color.WHITE, false, 1.0 + float(fl[q][4]) * 8.0, minf(float(fl[q][4]), 1.0)))
			_field_mm(cm, fbuf[q], 20)
			continue
		var fm := Blossom.make(rng, str(fl[q][0]), Color(fl[q][2]), true)
		fm.surface_set_material(0, ExploreShaders.material("flower", {"reach": 400.0, "glow": float(fl[q][4]), "centre": down}))
		_field_mm(fm, fbuf[q], 20)


func _field_mm(m: Mesh, buf: PackedFloat32Array, per: int) -> void:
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
	vp.add_child(mi)


## Moves the camera back along its angle until the board and the bench fit between the menus
func _fit_camera() -> void:
	var pts: Array = []
	for c: Vector2i in [Vector2i(0, 0), Vector2i(Game.BOARD_COLS - 1, 0), Vector2i(0, Game.BOARD_ROWS - 1), Vector2i(Game.BOARD_COLS - 1, Game.BOARD_ROWS - 1)]:
		var w := _world(Hex.center(c))
		# (Dec 22: tighter fit - the board fills the screen, little landscape around it)
		pts.append(w + Vector3(-0.9, 0, -0.9))
		pts.append(w + Vector3(0.9, 0, 0.9))
		pts.append(w + Vector3(-0.9, 1.2, -0.9))
	pts.append(_bench_world(0) + Vector3(-1.0, 0, 1.0))
	pts.append(_bench_world(Game.BENCH_SIZE - 1) + Vector3(1.0, 0, 1.0))
	var target := Vector3(0, 0, bench_z * 0.18)
	var dir := Vector3(0, sin(deg_to_rad(BOARD_PITCH)), cos(deg_to_rad(BOARD_PITCH)))
	# (Dec 22) fit, then move the aim so the board + bench sit in the middle of the free area
	# (between the top bar and the shop), and fit again - the board fills the screen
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
		target.z += off / maxf(ppm, 1.0) / sin(deg_to_rad(BOARD_PITCH))
	cam3.position = target + dir * hi
	cam3.look_at(target, Vector3.UP)


func _fit_area() -> Rect2:
	return Rect2(20, 70, 1240, SHOP_TOP - 76.0)


func _fits(pts: Array) -> bool:
	var area := _fit_area()
	for w: Vector3 in pts:
		if cam3.is_position_behind(w):
			return false
		if not area.has_point(_proj(w)):
			return false
	return true


## Board (hex units) -> floor (metres). The board lies sideways: your rows (the high ones) on
## the left, the Umbra's on the right; the columns run from the back to the front.
func _world(p: Vector2) -> Vector3:
	return Vector3(-(p.y - bc.y), 0.0, p.x - bc.x)


func _hex_of(w: Vector3) -> Vector2:
	return Vector2(w.z + bc.x, -w.x + bc.y)


func _bench_world(i: int) -> Vector3:
	return Vector3((i - (Game.BENCH_SIZE - 1) / 2.0) * BENCH_STEP_M, 0.0, bench_z)


## 3D point -> screen (interface coordinates 1280 x 720)
func _proj(w: Vector3) -> Vector2:
	return cam3.unproject_position(w) * Vector2(1280, 720) / Vector2(vp.size)


## Pixels per metre on the screen at a floor point (things further back are drawn smaller)
func _scale_w(w: Vector3) -> float:
	return (_proj(w + Vector3(0.5, 0, 0)) - _proj(w - Vector3(0.5, 0, 0))).length()


func _k(p: Vector2) -> float:
	return _scale_w(_world(p)) / S


## Where on the floor the mouse points (y = 0), or a far point
func _floor_at(screen: Vector2) -> Vector3:
	var q := screen * Vector2(vp.size) / Vector2(1280, 720)
	var o := cam3.project_ray_origin(q)
	var d := cam3.project_ray_normal(q)
	if d.y > -0.0001:
		return Vector3(9999, 0, 9999)
	return o + d * (-o.y / d.y)


## Highlights the hex under a dragged creature (on your half)
func _light_cell(c: Vector2i) -> void:
	if c == lit_cell:
		return
	board3.light(lit_cell, false)
	lit_cell = c
	board3.light(c, true)


# ================================================================== the 3D presentation
## The fighter's unit, or null
func _fu(idx: int) -> Variant:
	if sim == null or idx < 0 or idx >= sim.fighters.size():
		return null
	return sim.fighters[idx]["u"]


## A creature's chest on the field (world), for shots and impacts
func _chest_w(idx: int) -> Vector3:
	var f: Dictionary = sim.fighters[idx]
	var u: Dictionary = f["u"]
	return _world(f["pos"]) + Vector3(0, actors.chest(u) if actors else 0.7, 0)


func _reset_presentation() -> void:
	present.clear()
	pending.clear()
	death_shown.clear()
	end_wait = 0.0
	if bfx:
		bfx.clear()
	if actors:
		for key in actors.actors:
			actors.revive(actors.actors[key]["u"])


## Everything still waiting is shown at once (round over)
func _flush_presentation() -> void:
	for g: Dictionary in present:
		_land(g)
	present.clear()


## The sim's events of this frame, grouped by attack: everything that follows a "shot" (damage,
## dodges, splash, chain lightning, a defeat, a heal on kill) belongs to that attack and is shown
## when it lands. Other events (poison / burn ticks, regeneration heals, blink) show at once.
func _take_events_3d() -> void:
	var group: Variant = null
	for e: Dictionary in sim.events:
		if e["type"] == "shot":
			var src := int(e.get("src", -1))
			var su: Variant = _fu(src)
			var el := CreatureGear.weapon_element(su["species"]) if su != null else "pebble"
			group = {"fire": pclock + CreatureModel.HIT_T / maxf(speed, 1.0), "src": src, "tgt": int(e.get("tgt", -1)),
				"el": el, "ranged": bool(e["ranged"]), "events": [], "fired": false}
			present.append(group)
			if su != null and actors:
				actors.act(su, "attack")
			continue
		if group != null:
			(group["events"] as Array).append(e)
			if e["type"] == "dmg":
				var ix := int(e.get("idx", -1))
				pending[ix] = float(pending.get(ix, 0.0)) + float(e["amount"])
			continue
		_show_event(e)
	sim.events.clear()


## Attacks whose moment has come: the shot leaves the weapon (or the blow lands)
func _run_presentation(delta: float) -> void:
	pclock += delta
	if sim == null:
		return
	for g: Dictionary in present.duplicate():
		if bool(g["fired"]) or pclock < float(g["fire"]):
			continue
		g["fired"] = true
		var src := int(g["src"])
		var tgt := int(g["tgt"])
		if tgt < 0:
			_land(g)
			present.erase(g)
			continue
		var to := _chest_w(tgt)
		if bool(g["ranged"]):
			var su: Variant = _fu(src)
			var from: Vector3 = actors.muzzle(su) if su != null and actors.shows(su) else _chest_w(src)
			Snd.ui(str(SHOT_SOUND.get(str(g["el"]), "shot_arrow")), 0.55, randf_range(0.92, 1.1))
			bfx.shot(str(g["el"]), from, to, func():
				_land(g)
				present.erase(g))
		else:
			# a melee blow: it lands now, at the target
			bfx.impact(str(g["el"]), to, true)
			_land(g)
			present.erase(g)


const SHOT_SOUND := {"pebble": "shot_arrow", "glacia": "shot_ice", "mycelia": "shot_spore", "aquora": "shot_water", "verdis": "shot_arrow",
	"ferrum": "shot_heavy", "voltara": "shot_spark", "solara": "shot_beam", "sun": "shot_beam"}


## The attack lands: its damage, dodge, splash, lightning, defeat ... are shown now
func _land(g: Dictionary) -> void:
	if bool(g.get("landed", false)):
		return
	g["landed"] = true
	for e: Dictionary in g["events"]:
		if e["type"] == "dmg":
			var ix := int(e.get("idx", -1))
			pending[ix] = maxf(0.0, float(pending.get(ix, 0.0)) - float(e["amount"]))
		_show_event(e)


## One event made visible: a number, a flinch, a defeat, a ring, lightning
func _show_event(e: Dictionary) -> void:
	var v: Dictionary = e.duplicate()
	match str(e["type"]):
		"phase":
			_banner(str(e["text"]), Retro.ORANGE)
			for f: Dictionary in sim.fighters:       # (the overlord rears up)
				if f["u"].get("boss", false) and actors != null:
					actors.act(f["u"], "special")
			return
		"dmg":
			var u: Variant = _fu(int(e.get("idx", -1)))
			if u != null and actors and not bool(e.get("indirect", false)):
				actors.act(u, "hurt")
				Snd.ui("hit", 0.42, randf_range(0.9, 1.12))
			v["life"] = 0.8
			v["off"] = Vector2(randf_range(-10, 10), 0)
		"heal":
			v["life"] = 0.8
			v["off"] = Vector2(randf_range(-10, 10), 0)
			if bfx and sim != null and int(e.get("idx", -1)) >= 0:
				var hw := _world(sim.fighters[int(e["idx"])]["pos"])
				bfx.heal(hw + Vector3(0, 0.1, 0))
				Snd.ui("heal", 0.3)
		"text":
			v["life"] = 0.8
			v["off"] = Vector2(randf_range(-10, 10), 0)
		"death":
			var ix := int(e.get("idx", -1))
			death_shown[ix] = true
			var u2: Variant = _fu(ix)
			if u2 != null and actors:
				actors.defeat(u2)
				Snd.ui("die", 0.6)
				bfx.death(CreatureGear.weapon_element(u2["species"]), _chest_w(ix))
			return
		"burst":
			if bfx:
				var bw := _world(e["pos"])
				bfx.ring(bw + Vector3(0, 0.08, 0), float(e["radius"]) * 1.0, Color(e["color"]))
				bfx.impact("glacia" if Color(e["color"]).b > 0.9 else "mycelia", bw + Vector3(0, 0.6, 0), true)
			return
		"zap":
			if bfx:
				var a := int(e.get("a", -1))
				var b := int(e.get("b", -1))
				if a >= 0 and b >= 0:
					bfx.arc(_chest_w(a), _chest_w(b))
			return
		"blink":
			if bfx:
				bfx.flash("voltara", _world(e["from"]) + Vector3(0, 0.7, 0), 1.2)
				bfx.flash("voltara", _world(e["to"]) + Vector3(0, 0.7, 0), 1.2)
			return
		_:
			v["life"] = 0.45
	v["max"] = v["life"]
	fx.append(v)
	if fx.size() > 160:
		fx = fx.slice(fx.size() - 160)


## Health a fighter shows: blows still flying have not hurt it yet
func _shown_hp(f: Dictionary) -> float:
	return clampf(float(f["hp"]) + float(pending.get(int(f["idx"]), 0.0)), 0.0, float(f["max_hp"]))


func _fighter_visible(f: Dictionary) -> bool:
	var ix := int(f["idx"])
	if not death_shown.get(ix, false):
		return true
	return actors != null and not actors.is_gone(f["u"])


## Every creature on the field this frame: models placed, turned, walking or idle
func _update_actors(delta: float) -> void:
	shown3d.clear()
	if actors == null:
		return
	actors.rate = speed
	var right := Vector3(1, 0, 0)
	if phase == "prep" or sim == null:
		for w in wave:
			_put(w[0], _world(Hex.center(w[1])), -right, 1, 0.0, delta)
		for id in board:
			if drag_u != null and drag_u["id"] == id:
				continue
			var u: Variant = _unit_by_id(id)
			if u != null:
				_put(u, _world(Hex.center(board[id])), right, 0, 0.0, delta)
	else:
		for f in sim.fighters:
			if not _fighter_visible(f):
				continue
			var at := _world(f["pos"])
			var face := Vector3.INF
			var aim := Vector3.INF
			var spd := 0.0
			if f["moving"] and f["alive"]:
				face = _world(Hex.center(f["to_cell"]))
				spd = Hex.SQ3 / maxf(float(f["move_dur"]), 0.05) * speed
			var ti := int(f["target"])
			if ti >= 0 and sim.fighters[ti]["alive"]:
				aim = _chest_w(ti)
				if not f["moving"]:
					face = _world(sim.fighters[ti]["pos"])
			actors.place(f["u"], at, face if face != Vector3.INF else at + (right if f["team"] == 0 else -right), int(f["team"]), spd, aim, delta)
			if actors.shows(f["u"]):
				shown3d[f["u"]["id"]] = true
	for i in bench.size():
		var bu: Variant = bench[i]
		if bu != null and (drag_u == null or drag_u["id"] != bu["id"]):
			var bw := _bench_world(i)
			if actors.place(bu, bw, bw + Vector3(0, 0, 4), 0, 0.0, Vector3.INF, delta, false):
				shown3d[bu["id"]] = true
	actors.end_frame(delta)


func _put(u: Dictionary, at: Vector3, face_dir: Vector3, team: int, spd: float, delta: float) -> void:
	if actors.place(u, at, at + face_dir, team, spd, at + face_dir * 6.0 + Vector3(0, 0.6, 0), delta):
		shown3d[u["id"]] = true


## Health bar (and shield, status marks) over a 3D creature
func _bar3(f: Dictionary) -> void:
	var u: Dictionary = f["u"]
	var w := _world(f["pos"])
	var top := _proj(w + Vector3(0, actors.top(u), 0))
	var bw := clampf(_scale_w(w) * 1.1, 26.0, 70.0)
	var y := top.y - 6.0
	var hp := _shown_hp(f) / float(f["max_hp"])
	layer.draw_rect(Rect2(top.x - bw / 2 - 1, y - 1, bw + 2, 7), Color(0, 0, 0, 0.7))
	layer.draw_rect(Rect2(top.x - bw / 2, y, bw * hp, 5), UI.GREEN if f["team"] == 0 else UI.RED)
	if f["shield"] > 0.0:
		layer.draw_rect(Rect2(top.x - bw / 2, y - 4, bw * clampf(f["shield"] / f["max_hp"], 0.0, 1.0), 3), Color("#c9c3ff"))
	# status marks beside the bar: frost (slowed), roots, poison, burning
	var sx := top.x + bw / 2 + 6
	if f["slow_t"] > 0.0:
		layer.draw_circle(Vector2(sx, y + 2), 3.5, Color("#9fdcff"))
		sx += 9
	if f["root_t"] > 0.0:
		layer.draw_circle(Vector2(sx, y + 2), 3.5, Color("#3fae5a"))
		sx += 9
	for d in f["dots"]:
		layer.draw_circle(Vector2(sx, y + 2), 3.5, Color("#9dff6b") if d["kind"] == "poison" else Color("#ff9a2e"))
		sx += 9
		break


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
	# (Dec 24) the light is only tinted, never coloured; when it gets dark your floodlights go on
	sun3.light_energy = sun_e
	sun3.light_color = _grey(sun_c, 0.45)
	env3.ambient_light_energy = amb_e
	env3.ambient_light_color = _grey(amb_c, 0.40)
	var dim := 1.0 if time == "night" else (0.32 if time == "dusk" else 0.02)
	if weather in ["storm", "rain"]:
		dim = maxf(dim, 0.24)
	if time == "day":
		env3.ambient_light_energy *= 0.86
		sun3.light_energy *= 0.92
	board3.flood(dim)
	sky3.sky_top_color = top
	sky3.sky_horizon_color = hor
	env3.fog_density = fog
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
	p.emission_box_extents = Vector3(16, 0.5, 14)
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
	p.global_position = _world(bc) + p.position
	weather_fx = p


## The "? Guide" button (right, under the shop panel): how a battle works - hidden until asked
func _first_guides() -> void:
	if _friendly():
		UI.guide_button(self, "A friendly fight", FRIENDLY_INFO, UI.GOLD, Vector2(1280 - 12 - 132 - 8 - 92, 13), Vector2(920, 150), 340.0)
		return
	var txt := "Drag creatures from the shop (bottom) onto your half of the board, then press Fight now! - or wait for the timer. Win %d combats before %d lives are gone.\n\n·  Two creatures of one element on the board give a team bonus (left).\n·  The weather and the time of day make some elements stronger (left, Battlefield).\n·  Right-click any creature to read its strengths." % [Game.WIN_ROUNDS, Game.LIVES]
	if planet_n == Game.SUN:
		txt += "\n\nThe Sun: the ground burns - creatures without the Sun or Solara element lose health all the time. In the last combat the Umbra Overlord fights itself: at 2/3 of its health it raises a shield and throws solar flares, at 1/3 it rages."
	UI.guide_button(self, "How a battle works", txt, UI.GOLD, Vector2(1280 - 12 - 132 - 8 - 92, 13), Vector2(920, 150), 340.0)


# ================================================================== friendly fights (Dec 30)
const FRIENDLY_INFO := "One combat against the team a friend has left behind - they do not have to be there.\n\nTake up to five of your creatures (below) and drag them where they shall stand. Drop one on the cards to put it back.\n\nThe weaker team is lifted until both are equally strong. So it does not matter who has played longer: team bonuses, the weather and the right places decide.\n\nThe first fight against a friend every day makes your friendship grow, and the first win of the day pays shards."


func _friendly() -> bool:
	return not duel.is_empty()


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
	wave = duel.get("army", [])
	var a := str(Game.online.get("code", ""))
	var b := str(duel.get("code", ""))
	field_rng.seed = hash(Time.get_date_string_from_system(true) + (a + b if a < b else b + a))
	field = BattleField.roll(planet_n, field_rng)
	CrewBank.wish(wave.map(func(w: Array) -> Dictionary: return w[0]))
	_field_look()


## Lifts the weaker team until both are worth the same. (Copies: your own creatures stay as they are)
func _even(mine: Array) -> void:
	for l: Array in [mine, wave]:
		for w: Array in l:
			w[0] = (w[0] as Dictionary).duplicate()
			w[0].erase("boost")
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
	round_l.text = "Your friends fight against this team while you are away" if _stationing() else "You against %s  ·  the weaker team is lifted: an even fight" % duel["name"]
	places_l.text = "Team %d / %d" % [_board_count(), places]
	place_b.text = "More  ›"
	fight_b.disabled = phase != "prep"
	if phase != "over" and not _stationing():
		var lv := 0
		for w: Array in wave:
			lv = maxi(lv, Game.level(w[0]))
		wave_l.text = "%s  ·  %d creature%s, up to Lv %d" % [duel["name"], wave.size(), "" if wave.size() == 1 else "s", lv]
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


func _finish_duel() -> void:
	phase = "over"
	_close_info()
	_show_detail(null)
	var won := sim.winner == 0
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
