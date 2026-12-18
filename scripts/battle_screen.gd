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
const SHOP_TOP := 588.0               # (about) the top of the shop, always shown at the bottom
const CARD_SIZE := Vector2(150, 84)   # every shop card has exactly this size (also "sold" ones)
const SIDE_W := 132.0                 # width of the coins / seats / lock column of the shop

var main
var planet_n := 1
var stars: Array
var t := 0.0

# battle state
var phase := "prep"            # prep, fight, result, over
var wins := 0
var losses := 0
var coins: int = Game.START_COINS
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
	var tl := UI.label("Battle for %s" % pl["name"], 18, Color(pl["accent"]).lerp(UI.TEXT, 0.4))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(tl)
	trow.add_child(UI.info_button("How a battle works", "A battle is several combats (rounds). Win %d combats before your %d lives are gone and %s is free.\n\n1. Prepare (%d s): buy creatures in the shop, drag them onto your (left, blue) half of the board. The bench in front holds extra creatures - they do not fight.\n2. Fight: the creatures walk and fight on their own. \"Fight now!\" starts early, \"Speed\" makes it faster.\n3. A won combat gives battle coins (more after every win). A lost one costs a life.\n\nMenu: symbols, creature look, give up." % [Game.WIN_ROUNDS, Game.LIVES, pl["name"], int(Game.PREP_TIME)], Color(pl["accent"]).lerp(UI.GOLD, 0.5)))
	round_l = UI.wrap_label("", 13, UI.TEXT, 280)
	left.add_child(round_l)
	timer_l = UI.label("", 20, UI.CYAN)
	left.add_child(timer_l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	left.add_child(row)
	fight_b = UI.button("Fight now!", UI.GOLD, Vector2(130, 38), 16)
	fight_b.pressed.connect(_start_fight)
	row.add_child(fight_b)
	speed_b = UI.button("Speed 1x", UI.CYAN, Vector2(70, 38), 13)
	speed_b.pressed.connect(_toggle_speed)
	row.add_child(speed_b)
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
	var look_b := UI.button("Creature look: %s  (F5)" % Art.STYLE_NAMES[Art.style], UI.PINK, Vector2(260, 36), 14)
	look_b.pressed.connect(func():
		Art.next_style()
		look_b.text = "Creature look: %s  (F5)" % Art.STYLE_NAMES[Art.style])
	mv.add_child(look_b)
	var quit := UI.button("Give up", UI.RED.lerp(UI.GREY, 0.4), Vector2(260, 36), 14)
	quit.pressed.connect(func(): main.show_map())
	mv.add_child(quit)
	# messages (round won / lost ...): top centre
	banner_l = UI.wrap_label("", 17, UI.GOLD, 520)
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_l.position = Vector2(380, 50)
	banner_l.add_theme_color_override("font_outline_color", Color.BLACK)
	banner_l.add_theme_constant_override("outline_size", 6)
	add_child(banner_l)

	# top right, small: the enemy wave; the creature under the mouse appears below it
	var rp := UI.panel(UI.RED.lightened(0.2))
	rp.custom_minimum_size = Vector2(250, 0)
	add_child(rp)
	UI.pin_top_right(rp, 12.0, 12.0)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 3)
	rp.add_child(right)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 8)
	right.add_child(wrow)
	wave_l = UI.label("", 15, UI.RED.lightened(0.3))
	wave_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(wave_l)
	wrow.add_child(UI.info_button("The Umbra wave", "The enemies of this combat stand on the right half of the board: how many there are and their level.\n\nPoint at any creature (yours or theirs) to see it in this panel: name, level, health (HP), attack (ATK), range and its strengths.\n\nRight-click a creature for a window that explains each of its strengths.", UI.RED.lightened(0.2)))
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
	for sy: Dictionary in syn:
		var el := str(sy["el"])
		var pl: Dictionary = Game.planet(Game.planet_index(el))
		var c := int(sy["count"])
		var tier := int(sy["tier"])
		var bar := ""
		for i in 4:
			bar += "■" if i < c else "□"
		var txt := "%s %s  %s" % [bar, pl["name"], sy["name"]]
		if tier > 0:
			txt += ": " + str(sy["desc"])
		else:
			txt += "  (1 more: %s)" % BattleField.SYNERGIES[el]["desc"][0]
		var l := UI.wrap_label(txt, 12, Color(pl["color"]).lerp(UI.TEXT, 0.35) if tier > 0 else UI.SOFT, 280)
		side_box.add_child(l)
	side_box.add_child(HSeparator.new())
	var fh := HBoxContainer.new()
	side_box.add_child(fh)
	var fl := UI.label("Battlefield", 15, UI.GOLD)
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fh.add_child(fl)
	fh.add_child(UI.info_button("The battlefield", "Every combat is fought in the planet's weather and at a time of day - shown here while you prepare. Some elements are stronger in it, some weaker. That counts for the Umbra too: they fight with this planet's element.\n\nThe Umbra are a bit stronger at night. The weather can change from one combat to the next.", UI.GOLD))
	for line: Array in BattleField.describe(field):
		side_box.add_child(UI.wrap_label(str(line[0]), 12, line[1], 280))


func _toggle_menu() -> void:
	menu_box.visible = not menu_box.visible




## Small info box (right side). Right-click a creature for its strengths.
func _show_detail(u) -> void:
	for c in detail.get_children():
		c.queue_free()
	if u == null:
		return
	var st := Game.unit_stats(u)
	var who := "Umbra" if u["id"] < 0 and not u.get("merc", false) else ("volunteer" if u.get("merc", false) else "yours")
	var nm := UI.label("%s  ·  %s" % [u["name"], who], 14, UI.RED.lightened(0.3) if who == "Umbra" else UI.TEXT)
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
	place_b.pressed.connect(_buy_place)
	row.add_child(place_b)
	lock_b = UI.icon_button("unlock", "Lock the shop: keep these creatures for the next round", UI.CYAN, Vector2(36, 30))
	lock_b.pressed.connect(_toggle_lock)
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
		var cs := UI.style(Color(UI.PANEL, 0.6), Color(UI.CYAN, 0.4), 10, 1)
		cs.set_content_margin_all(6)
		card.add_theme_stylebox_override("panel", cs)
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
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_child(vb)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 4)
		top.mouse_filter = Control.MOUSE_FILTER_PASS
		vb.add_child(top)
		var art := Control.new()
		art.custom_minimum_size = Vector2(40, 40)
		art.mouse_filter = Control.MOUSE_FILTER_PASS
		art.draw.connect(func(): Art.draw_unit(art, u, Vector2(20, 21), minf(Art.unit_radius(u, 12.0), 16.0), 0, 0.0, 1.0))
		top.add_child(art)
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 2)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.mouse_filter = Control.MOUSE_FILTER_PASS
		top.add_child(info)
		var text_w := CARD_SIZE.x - 12.0 - 40.0 - 4.0
		var nl := UI.label(u["name"], 13)
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nl.custom_minimum_size = Vector2(text_w, 0)
		info.add_child(nl)
		# the strength symbols get a fixed strip; many symbols are cut off instead of widening the card
		var strip := Control.new()
		strip.custom_minimum_size = Vector2(text_w, 16)
		strip.clip_contents = true
		strip.mouse_filter = Control.MOUSE_FILTER_PASS
		info.add_child(strip)
		strip.add_child(UI.strength_row(u["strengths"], 15.0))
		var price := Game.unit_price(u)
		var b := UI.button("Buy   %d" % price, UI.GOLD, Vector2(CARD_SIZE.x - 12.0, 26), 13)
		b.disabled = phase != "prep" or coins < price or not _has_space()
		b.pressed.connect(func(): _buy(i))
		vb.add_child(b)
	_place_shop.call_deferred()


func _has_space() -> bool:
	return _board_count() < places or bench.has(null)


func _buy(i: int) -> void:
	var u: Variant = shop[i]
	if u == null or phase != "prep":
		return
	var price := Game.unit_price(u)
	if coins < price or not _has_space():
		return
	coins -= price
	owned.append(u)
	shop[i] = null
	if _board_count() < places:
		board[u["id"]] = _free_cell_for(u)
	else:
		bench[bench.find(null)] = u
	_refresh()


func _sell(u: Dictionary) -> void:
	coins += Game.unit_price(u)
	_remove_from_slots(u)
	owned = owned.filter(func(o): return o["id"] != u["id"])
	_refresh()


func _buy_place() -> void:
	var cost := Game.place_cost(places)
	if phase != "prep" or coins < cost or places >= Game.MAX_PLACES:
		return
	coins -= cost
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

func _radius(u: Dictionary) -> float:
	return minf(Art.unit_radius(u, 19.0), 25.0)


# ================================================================== rounds
func _new_wave() -> void:
	wave = Game.enemy_wave(planet_n, wins + 1)
	field = BattleField.roll(planet_n, field_rng)
	_field_look()
	if planet_n == Game.SUN and wins + 1 >= Game.WIN_ROUNDS:
		banner_l.text = "The last combat: the Umbra Overlord itself!"
		banner_l.add_theme_color_override("font_color", UI.ORANGE)


func _start_fight() -> void:
	if phase != "prep":
		return
	_drop_drag()
	phase = "fight"
	var mine := []
	for id in board:
		mine.append([_unit_by_id(id), board[id]])
	sim = BattleSim.new()
	sim.setup(mine, wave, field)
	fx.clear()
	_reset_presentation()
	_refresh()


func _end_fight() -> void:
	var text := ""
	if sim.winner == 0:
		var reward := Game.win_reward(wins)
		wins += 1
		coins += reward
		text = "Round won!  +%d coins" % reward
	else:
		losses += 1
		coins += Game.LOSS_REWARD
		text = "Round lost...  one life gone (+%d coin)" % Game.LOSS_REWARD
	if wins >= Game.WIN_ROUNDS or losses >= Game.LIVES:
		_finish_battle()
		return
	phase = "result"
	result_t = 2.5
	banner_l.text = text
	banner_l.add_theme_color_override("font_color", UI.GREEN if sim.winner == 0 else UI.RED)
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
	_new_wave()
	banner_l.text = ""
	_refresh()


func _finish_battle() -> void:
	phase = "over"
	var pl: Dictionary = Game.PLANETS[planet_n]
	for c in over_box.get_children():
		c.queue_free()
	_close_info()
	_show_detail(null)
	var victory := wins >= Game.WIN_ROUNDS
	var freed_before := Game.conquered
	var reward := Game.battle_reward(planet_n, victory, wins)
	Game.add_reward(reward)
	var lines: Array = []        # progress lines: [text, colour]
	if victory:
		banner_l.add_theme_color_override("font_color", UI.GREEN)
		banner_l.text = "%s is free!" % pl["name"]
		if planet_n == Game.SUN:
			Game.conquer(planet_n)
			Game.sun_freed = true
			Game.save_game()
			banner_l.text = "The Sun is free!"
			lines.append(["The Umbra Overlord is defeated - every planet is free again!", UI.GOLD])
			lines.append(["The Sun shines on all eight worlds. The Scrappers, Frostlings, Sporekin, Tidefolk, Thornbacks, Forgeborn, Arcwings and Lumen have their technology back.", UI.TEXT])
			lines.append(["Your crew stays with you: keep exploring the freed planets, fill the field guides and breed legends.", UI.CYAN])
		else:
			Game.conquer(planet_n)
			lines.append(["You can now land on %s: catch its animals and genmod creatures with its element." % pl["name"], UI.GREEN])
			lines.append(["+%d shards  ·  +1 hybreeding energy" % (Game.FREE_REWARD * int(pow(2.0, float(planet_n)))), UI.PINK])
	else:
		banner_l.add_theme_color_override("font_color", UI.RED)
		banner_l.text = "Defeat on %s" % pl["name"]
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

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.06, 0.0) if victory else Color(0.08, 0.0, 0.02, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var tw := root.create_tween()
	tw.tween_property(dim, "color:a", 0.82, 0.5)

	# rays / sparks (victory) or falling ash (defeat), drawn every frame
	end_fx = Control.new()
	end_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_fx.draw.connect(_draw_end_fx)
	root.add_child(end_fx)

	# big title
	var title := Label.new()
	title.text = "VICTORY!" if victory else "DEFEAT"
	title.add_theme_font_override("font", UI.bold_font())
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", UI.GOLD if victory else UI.RED)
	title.add_theme_color_override("font_outline_color", Color("#2a1203") if victory else Color("#1a0006"))
	title.add_theme_constant_override("outline_size", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(1280, 130)
	title.position = Vector2(0, 70)
	title.pivot_offset = Vector2(640, 65)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title)
	var tt := root.create_tween()
	if victory:
		title.scale = Vector2(0.2, 0.2)
		title.modulate.a = 0.0
		tt.set_parallel(true)
		tt.tween_property(title, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tt.tween_property(title, "modulate:a", 1.0, 0.3)
	else:
		title.position.y = -140
		tt.tween_property(title, "position:y", 70.0, 0.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var sub := UI.label(("%s is free from the Umbra!" % pl["name"]) if victory else ("The Umbra kept %s ..." % pl["name"]), 22, UI.TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.size = Vector2(1280, 40)
	sub.position = Vector2(0, 200)
	sub.modulate.a = 0.0
	root.add_child(sub)
	root.create_tween().tween_property(sub, "modulate:a", 1.0, 0.5).set_delay(0.6)

	# panel with rewards and progress
	var panel := UI.panel(UI.GOLD if victory else UI.RED)
	panel.custom_minimum_size = Vector2(640, 0)
	panel.position = Vector2(320, 262)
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
	var gem_l := UI.label("+0", 26, Color("#9ff3ff"))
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
	bar.custom_minimum_size = Vector2(600, 20)
	bar.add_theme_stylebox_override("background", UI.style(Color(0.1, 0.1, 0.2), UI.GREY, 8, 1))
	bar.add_theme_stylebox_override("fill", UI.style(UI.GREEN, UI.GREEN, 8, 0))
	vb.add_child(bar)
	if Game.conquered > freed_before:
		root.create_tween().tween_property(bar, "value", float(Game.conquered), 0.9).set_delay(1.6).set_trans(Tween.TRANS_CUBIC)
	for ln in lines:
		vb.add_child(UI.wrap_label(ln[0], 16, ln[1], 600))

	# buttons
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var map_b := UI.button("Galaxy map", UI.GOLD if victory else UI.CYAN, Vector2(200, 48), 18)
	map_b.pressed.connect(func(): main.show_map())
	row.add_child(map_b)
	if not victory:
		var again := UI.button("Try again", UI.GOLD, Vector2(180, 48), 18)
		again.pressed.connect(func(): main.show_battle(planet_n))
		row.add_child(again)
		var lab := UI.button("Hybreeding", UI.PINK, Vector2(180, 48), 18)
		lab.pressed.connect(func(): main.show_breed())
		row.add_child(lab)


func _draw_end_fx() -> void:
	if end_fx == null:
		return
	var c := Vector2(640, 135)
	if end_win:
		# turning golden rays behind the title
		var a := clampf(end_t / 0.8, 0.0, 1.0)
		for i in 16:
			var ang := end_t * 0.4 + TAU * i / 16.0
			var p1 := c + Vector2(cos(ang - 0.07), sin(ang - 0.07)) * 900.0
			var p2 := c + Vector2(cos(ang + 0.07), sin(ang + 0.07)) * 900.0
			end_fx.draw_colored_polygon(PackedVector2Array([c, p1, p2]), Color(1.0, 0.8, 0.3, 0.10 * a))
		Art.glow(end_fx, c, 220.0, Color(UI.GOLD, 0.5 * a), 0.35)
		# sparks flying out
		for i in 40:
			var k := fmod(end_t * 0.5 + i * 0.137, 1.0)
			var ang := i * 2.399
			var p := c + Vector2(cos(ang), sin(ang)) * (60.0 + k * 520.0)
			end_fx.draw_circle(p, 3.0 * (1.0 - k) + 1.0, Color(1.0, 0.9, 0.5, (1.0 - k) * a))
	else:
		# slowly falling grey-red ash
		for i in 60:
			var x := fmod(i * 97.3, 1280.0) + sin(end_t + i) * 12.0
			var y := fmod(i * 53.1 + end_t * (30.0 + (i % 5) * 12.0), 760.0) - 20.0
			end_fx.draw_circle(Vector2(x, y), 2.0 + (i % 3), Color(0.6, 0.25, 0.3, 0.45))


## "Reward: (coin) +40  (gem) +0"
func _add_reward_row(r: Dictionary) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.add_child(UI.label("Reward:", 17, UI.TEXT))
	hb.add_child(UI.icon("coin", 24.0))
	hb.add_child(UI.label("+%d" % int(r["coins"]), 18, UI.GOLD))
	if int(r["gems"]) > 0:
		hb.add_child(UI.icon("gem", 24.0))
		hb.add_child(UI.label("+%d" % int(r["gems"]), 18, Color("#9ff3ff")))
	over_box.add_child(hb)


func _refresh() -> void:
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
				banner_l.text = "No free seat - buy one first!"
				banner_l.add_theme_color_override("font_color", UI.RED)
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
			banner_l.text = str(e["text"])
			banner_l.add_theme_color_override("font_color", UI.ORANGE)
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
	var pl: Dictionary = Game.PLANETS[planet_n]
	var ec := _cell_px(Vector2i(0, 1))
	_text(font, ec + Vector2(-100, -40 * _k(Hex.center(Vector2i(0, 1)))), "%s's army" % pl["name"], 200, 14, Color(UI.RED).lightened(0.3))
	var mc := _cell_px(Vector2i(0, Game.BOARD_ROWS - 2))
	_text(font, mc + Vector2(-100, -40 * _k(Hex.center(Vector2i(0, Game.BOARD_ROWS - 2)))), "your army", 200, 14, Color(UI.CYAN).lightened(0.3))
	# the hex under a dragged creature lights up (on the 3D floor)
	var drag_cell := Vector2i(-1, -1)
	if drag_u != null:
		drag_cell = _cell_at(get_local_mouse_position())
		if drag_cell.y < Game.BOARD_ROWS / 2:
			drag_cell = Vector2i(-1, -1)
	_light_cell(drag_cell)
	# bench label
	var b0 := _bench_px(0)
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
		top_layer.draw_string_outline(font, m + Vector2(-100, -44), "Sell: +%d coins" % Game.unit_price(drag_u), HORIZONTAL_ALIGNMENT_CENTER, 200, UI.fs(15), 5, Color.BLACK)
		top_layer.draw_string(font, m + Vector2(-100, -44), "Sell: +%d coins" % Game.unit_price(drag_u), HORIZONTAL_ALIGNMENT_CENTER, 200, UI.fs(15), UI.GOLD)
	Art.draw_unit(top_layer, drag_u, m, _radius(drag_u), 0, t, 1.0)


func _text(font: Font, at: Vector2, txt: String, width: float, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	layer.draw_string_outline(font, at, txt, align, width, UI.fs(size), 5, Color(0, 0, 0, 0.85))
	layer.draw_string(font, at, txt, align, width, UI.fs(size), col)


## A creature standing on the floor at screen point `foot`, k = its size factor there
func _unit_on(u: Dictionary, foot: Vector2, k: float, team: int, facing: float, pose := "") -> float:
	var r := _radius(u) * k
	Art.draw_unit(layer, u, foot - Vector2(0, r * 0.95), r, team, t, facing, pose)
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
	_text(font, Vector2(440, 700), "You: %d   ·   Enemy: %d" % [sim.alive(0).size(), sim.alive(1).size()], 400, 14, UI.SOFT)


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
const BOARD_PITCH := 52.0              # camera angle above the floor (degrees)
const BENCH_GAP := 2.3                 # bench row: metres in front of the board
const BENCH_STEP_M := 2.0              # metres between bench tiles

var vp: SubViewport
var cam3: Camera3D
var view3d: TextureRect
var layer: Control                     # the 2D drawing over the 3D view (creatures, bars, effects)
var tiles := {}                        # Vector2i -> MeshInstance3D
var bench_tiles: Array = []
var tile_mats := {}
var lit_cell := Vector2i(-1, -1)
var bc := Vector2.ZERO                 # board centre (hex units)
var bench_z := 0.0


func _build_3d() -> void:
	var pl: Dictionary = Game.PLANETS[planet_n]
	var pid := str(pl["id"])
	var biome: Dictionary = Biomes.get_biome(pid)
	var last := Hex.center(Vector2i(Game.BOARD_COLS - 1, Game.BOARD_ROWS - 1))
	bc = Vector2((last.x + Hex.SQ3 * 0.5) * 0.5, last.y * 0.5)
	bench_z = (last.x + Hex.SQ3 * 0.5) - bc.x + BENCH_GAP
	vp = SubViewport.new()
	var ws := Vector2i(get_window().size) if get_window() else Vector2i(1280, 720)
	vp.size = Vector2i(maxi(ws.x, 1280), maxi(ws.y, 720))
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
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
	env.ambient_light_energy = float(biome.get("ambient_energy", 0.6)) * 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(biome.get("sky_horizon", Color("#8090b0")))
	env.fog_density = 0.012
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	env3 = env
	sky3 = psm
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(biome.get("sun_color", Color.WHITE))
	sun.light_energy = clampf(float(biome.get("sun_energy", 1.0)), 0.6, 1.6)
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
	if pid == "sun":
		low = Color("#b0601a")
		high = Color("#ffd060")
		steep = Color("#702a08")
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 240)
	ground.mesh = pm
	ground.material_override = _ground_mat(low, high, steep, pid == "sun", island)
	vp.add_child(ground)
	# the hex board and the bench, lying on the ground
	var hex_mesh := _hex_mesh(0.93)
	var rim_mesh := _hex_mesh(1.0)
	tile_mats = {"mine": _tile_mat(Color(UI.CYAN, 0.3)), "enemy": _tile_mat(Color(UI.RED, 0.26)),
		"lit": _tile_mat(Color(UI.GOLD, 0.6)), "bench": _tile_mat(Color(UI.SOFT, 0.35)), "rim": _tile_mat(Color(0.02, 0.03, 0.06, 0.55))}
	for y in Game.BOARD_ROWS:
		for x in Game.BOARD_COLS:
			var c := Vector2i(x, y)
			var w := _world(Hex.center(c))
			var rim := MeshInstance3D.new()
			rim.mesh = rim_mesh
			rim.material_override = tile_mats["rim"]
			rim.position = w + Vector3(0, 0.02, 0)
			vp.add_child(rim)
			var tl := MeshInstance3D.new()
			tl.mesh = hex_mesh
			tl.material_override = tile_mats["mine"] if y >= Game.BOARD_ROWS / 2 else tile_mats["enemy"]
			tl.position = w + Vector3(0, 0.035, 0)
			vp.add_child(tl)
			tiles[c] = tl
	for i in Game.BENCH_SIZE:
		var bw := _bench_world(i)
		var rim2 := MeshInstance3D.new()
		rim2.mesh = rim_mesh
		rim2.material_override = tile_mats["rim"]
		rim2.position = bw + Vector3(0, 0.02, 0)
		vp.add_child(rim2)
		var bt := MeshInstance3D.new()
		bt.mesh = hex_mesh
		bt.material_override = tile_mats["bench"]
		bt.position = bw + Vector3(0, 0.035, 0)
		vp.add_child(bt)
		bench_tiles.append(bt)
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
	_fit_camera()


## Ground: the planet's soil colours as a noise pattern (with a bump map), tiled over the floor
func _ground_mat(low: Color, high: Color, steep: Color, glow: bool, island := false) -> StandardMaterial3D:
	var nz := FastNoiseLite.new()
	nz.seed = planet_n * 31 + 7
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.012
	nz.fractal_octaves = 5
	var g := Gradient.new()
	if island:
		# an island planet (Aquora): mostly its green land, with patches of beach sand
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.3, 0.65, 1.0])
		g.colors = PackedColorArray([low, low.darkened(0.1), high.darkened(0.15), high, high.darkened(0.2)])
	else:
		g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		g.colors = PackedColorArray([steep, low, high, high.lightened(0.15)])
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = nz
	tex.color_ramp = g
	var nrm := NoiseTexture2D.new()
	nrm.width = 512
	nrm.height = 512
	nrm.seamless = true
	nrm.noise = nz
	nrm.as_normal_map = true
	nrm.bump_strength = 8.0
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.normal_enabled = true
	m.normal_texture = nrm
	m.roughness = 0.95
	m.uv1_scale = Vector3(10, 10, 1)
	if glow:
		m.emission_enabled = true
		m.emission = high
		m.emission_energy_multiplier = 0.35
	return m


func _tile_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(c.r, c.g, c.b)
	m.emission_energy_multiplier = 0.35
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A flat hexagon (pointy top, like the board), radius r metres
func _hex_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := Hex.corners(Vector2.ZERO, r)
	for i in 6:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % 6]
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(-b.y, 0, b.x))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(-a.y, 0, a.x))
	return st.commit()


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
	while made < 34 and tries < 400:
		tries += 1
		var a := rng.randf() * TAU
		var d := rng.randf_range(10.0, 48.0)
		var p := Vector3(cos(a) * d, 0, sin(a) * d * 0.8 - 6.0)
		if absf(p.x) < 10.0 and p.z > -9.0 and p.z < bench_z + 3.0:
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


## Moves the camera back along its angle until the board and the bench fit between the menus
func _fit_camera() -> void:
	var pts: Array = []
	for c: Vector2i in [Vector2i(0, 0), Vector2i(Game.BOARD_COLS - 1, 0), Vector2i(0, Game.BOARD_ROWS - 1), Vector2i(Game.BOARD_COLS - 1, Game.BOARD_ROWS - 1)]:
		var w := _world(Hex.center(c))
		pts.append(w + Vector3(-1.2, 0, -1.2))
		pts.append(w + Vector3(1.2, 0, 1.2))
		pts.append(w + Vector3(-1.2, 1.6, -1.2))
	pts.append(_bench_world(0) + Vector3(-1.2, 0, 1.2))
	pts.append(_bench_world(Game.BENCH_SIZE - 1) + Vector3(1.2, 0, 1.2))
	var target := Vector3(0, 0, bench_z * 0.18)
	var dir := Vector3(0, sin(deg_to_rad(BOARD_PITCH)), cos(deg_to_rad(BOARD_PITCH)))
	var lo := 6.0
	var hi := 90.0
	for i in 26:
		var mid := (lo + hi) * 0.5
		cam3.position = target + dir * mid
		cam3.look_at(target, Vector3.UP)
		if _fits(pts):
			hi = mid
		else:
			lo = mid
	cam3.position = target + dir * hi
	cam3.look_at(target, Vector3.UP)


func _fits(pts: Array) -> bool:
	var area := Rect2(70, 96, 1140, SHOP_TOP - 110.0)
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
	if tiles.has(lit_cell):
		(tiles[lit_cell] as MeshInstance3D).material_override = tile_mats["mine"] if lit_cell.y >= Game.BOARD_ROWS / 2 else tile_mats["enemy"]
	lit_cell = c
	if tiles.has(c):
		(tiles[c] as MeshInstance3D).material_override = tile_mats["lit"]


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
			var from: Vector3 = actors.muzzle(su) if su != null and actors.model_of(su) != null else _chest_w(src)
			bfx.shot(str(g["el"]), from, to, func():
				_land(g)
				present.erase(g))
		else:
			# a melee blow: it lands now, at the target
			bfx.impact(str(g["el"]), to, true)
			_land(g)
			present.erase(g)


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
			banner_l.text = str(e["text"])
			banner_l.add_theme_color_override("font_color", UI.ORANGE)
			return
		"dmg":
			var u: Variant = _fu(int(e.get("idx", -1)))
			if u != null and actors and not bool(e.get("indirect", false)):
				actors.act(u, "hurt")
			v["life"] = 0.8
			v["off"] = Vector2(randf_range(-10, 10), 0)
		"heal":
			v["life"] = 0.8
			v["off"] = Vector2(randf_range(-10, 10), 0)
			if bfx and sim != null and int(e.get("idx", -1)) >= 0:
				var hw := _world(sim.fighters[int(e["idx"])]["pos"])
				bfx.heal(hw + Vector3(0, 0.1, 0))
		"text":
			v["life"] = 0.8
			v["off"] = Vector2(randf_range(-10, 10), 0)
		"death":
			var ix := int(e.get("idx", -1))
			death_shown[ix] = true
			var u2: Variant = _fu(ix)
			if u2 != null and actors:
				actors.defeat(u2)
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
			if actors.model_of(f["u"]) != null:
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
			fog *= 1.8
		"rain":
			sun_e *= 0.65
			top = top.lerp(Color("#3a404c"), 0.45)
			hor = hor.lerp(Color("#7a8290"), 0.4)
			fog *= 1.5
		"snow":
			sun_e *= 0.8
			hor = hor.lerp(Color("#e8f0ff"), 0.4)
			fog *= 1.6
		"fog":
			fog *= 2.6
		"dust":
			hor = hor.lerp(Color("#c8a878"), 0.5)
			fog *= 2.0
		"heat", "solar":
			sun_c = sun_c.lerp(Color("#ffb070"), 0.3)
			hor = hor.lerp(Color("#ffa050"), 0.3)
	sun3.light_energy = sun_e
	sun3.light_color = sun_c
	env3.ambient_light_energy = amb_e
	env3.ambient_light_color = amb_c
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
	var txt := "Drag creatures from the shop (bottom) onto your half of the board, then press Fight now! - or wait for the timer. Win %d combats before %d lives are gone.\n\n·  Two creatures of one element on the board give a team bonus (left).\n·  The weather and the time of day make some elements stronger (left, Battlefield).\n·  Right-click any creature to read its strengths." % [Game.WIN_ROUNDS, Game.LIVES]
	if planet_n == Game.SUN:
		txt += "\n\nThe Sun: the ground burns - creatures without the Sun or Solara element lose health all the time. In the last combat the Umbra Overlord fights itself: at 2/3 of its health it raises a shield and throws solar flares, at 1/3 it rages."
	UI.guide_button(self, "How a battle works", txt, UI.GOLD, Vector2(1176, 108), Vector2(920, 150), 340.0)
