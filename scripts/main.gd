extends Control
## Switches between the screens: galaxy map, crew, hybreeding lab, battle, planet maps.

var screen: Control
var top_info: Label
var top_coins: Label
var top_gems: Label
var top_shards: Label
var exit_menu: Control = null
var top_map_b: Button
var top_army_b: Button
var top_lab_b: Button = null           # (Dec 21) the fusion lab, with the animals waiting
var top_orders_b: Button = null
var top_friends_b: Button = null
var top_step: Label = null             # (Dec 21) the next step, under the top bar
var top_breed_badge: Control = null
var ready_notice: Control = null      # "Breeding complete!" message (until acknowledged)
var t := 0.0
var touring := false
var back_b: Button = null             # (Dec 18) "Back to the galaxy map" on every other screen


func _ready() -> void:
	ShaderStore.prepare()                    # (before the first picture)
	ExploreShaders.ensure_globals()          # (before the first material: one made earlier would never see them)
	theme = UI.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS   # the menu still works while the game is paused
	# start in fullscreen (F11 switches back to a window)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	# the automatic test run (user://autotest.txt, see AutoTest): straight to a planet
	if AutoTest.wanted():
		var at := AutoTest.new()
		at.main = self
		add_child(at)
		at.start.call_deferred()
		return
	Game.hatched.connect(_on_hatched)
	var ra := Radio.new()
	add_child(ra)
	ra.news.connect(_radio_news)
	# (Dec 25) the first start after an update: the graphics are prepared once, on a page of their own
	if Commission.wanted():
		var co := Commission.new()
		co.next = show_accounts
		_set_screen(co)
		return
	show_accounts()


# ================================================================== breeding complete
## Shows the message once per finished breeding (also after the game was closed). In the lab the
## lab itself shows the egg, so there the message is not needed. The state is saved in Game.
func _check_ready_notice() -> void:
	if Game.needs_ready_notice():
		if screen is BreedScreen:
			Game.acknowledge_ready()
		elif not is_instance_valid(ready_notice):
			_show_ready_notice()
	elif is_instance_valid(ready_notice):
		_close_ready_notice()


func _show_ready_notice() -> void:
	var p := UI.panel(UI.CYAN)
	p.custom_minimum_size = Vector2(470, 0)
	p.position = Vector2(1280 - 490, 720 - 150)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	ready_notice = p
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	var egg := Control.new()
	egg.custom_minimum_size = Vector2(76, 76)
	egg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	egg.draw.connect(func(): Art.draw_icon(egg, "egg", egg.size / 2.0, 30.0, Color.WHITE, t))
	hb.add_child(egg)
	var tw_egg := egg.create_tween().set_loops()
	tw_egg.tween_callback(egg.queue_redraw).set_delay(0.03)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	hb.add_child(vb)
	vb.add_child(UI.wrap_label("Breeding complete! Your new creature is ready to hatch!", 16, UI.TEXT, 360))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var in_battle := screen is BattleScreen
	var go := UI.button("Open the lab (leaves the battle)" if in_battle else "Open the lab", UI.GOLD, Vector2(240 if in_battle else 170, 38), 14)
	go.pressed.connect(func():
		Game.acknowledge_ready()
		_close_ready_notice()
		show_breed())
	row.add_child(go)
	var later := UI.button("Later", UI.GREY.lightened(0.4), Vector2(80, 38), 14)
	later.tooltip_text = "The egg badge on the Hybreeding button stays until you hatch it"
	later.pressed.connect(func():
		Game.acknowledge_ready()
		_close_ready_notice())
	row.add_child(later)
	# slide in from the right
	p.position.x = 1300
	p.create_tween().tween_property(p, "position:x", 1280.0 - 490.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if exit_menu != null:
		move_child(exit_menu, -1)


func _close_ready_notice() -> void:
	if is_instance_valid(ready_notice):
		ready_notice.queue_free()
	ready_notice = null


## Little message at the bottom when a creature has hatched (on any screen)
func _on_hatched(child: Dictionary) -> void:
	var p := UI.panel(UI.PINK)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = Vector2(20, 640)
	var msg := "%s hatched! New %s with %d elements" % [child["name"], Game.species_name(child), Game.elements(child)]
	if child.has("copy_of"):
		msg = "Hybreeding finished: a copy of %s hatched (no hybrid this time)" % child["copy_of"]
	p.add_child(UI.label(msg, 17, UI.PINK.lightened(0.3)))
	add_child(p)
	var tw := p.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


## (Dec 25) The rooms of the ship have finer shadows than the planets (which set their own, SphereWorld)
static func menu_shadows() -> void:
	RenderingServer.directional_shadow_atlas_set_size(2048, true)


func _set_screen(s: Control) -> void:
	if screen:
		if not (screen is ExploreScreen):
			ShaderStore.keep_all(screen)
		screen.queue_free()
	screen = s
	CrewBank.rest = false
	CrewBank.closed = s is ExploreScreen     # (out on a planet nobody needs them)
	if CrewBank.closed:
		CrewBank.clear()
	else:
		menu_shadows()
	_music_for(s)
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.process_mode = Node.PROCESS_MODE_PAUSABLE   # screens stop while the menu is open
	add_child(s)
	_place_back(s)
	if is_instance_valid(ready_notice):
		move_child(ready_notice, -1)                 # the message stays on top of every screen
	if exit_menu != null:
		move_child(exit_menu, -1)


## (Dec 25) Every place has its own music (a planet looks after its own, see ExploreScreen._music)
func _music_for(s: Control) -> void:
	if s is ExploreScreen:
		if not (s as ExploreScreen).tour:
			Snd.music("flight", 1.6)
	elif s is BattleScreen:
		Snd.music("battle", 1.6)
	elif s is BreedScreen:
		Snd.music("lab")
	else:
		Snd.music("orbit")


## (Dec 18) Every screen except the galaxy map itself (and the player choice, the travel film)
## gets a back button in the top right corner, under the money: straight back to the galaxy map
## without the Esc menu. On a planet and in a battle it asks once more (a second click).
func _place_back(s: Control) -> void:
	if back_b != null and is_instance_valid(back_b):
		back_b.queue_free()
	back_b = null
	# (Dec 22: Hybreeding has the top bar with "Galaxy map" - the extra button lay over Parent 2)
	if s is MapScreen or s is AccountScreen or s is BreedScreen or s is Commission or touring:
		return
	var careful := s is ExploreScreen or s is BattleScreen
	var b := UI.button("<  Galaxy map", UI.CYAN, Vector2(132, 32), 13)
	UI.solid_back(b, UI.CYAN)
	b.modulate.a = 0.82 if s is ExploreScreen else 1.0
	b.tooltip_text = "Back to the galaxy map (Backspace)"
	b.position = Vector2(1280 - (12 if s is BattleScreen else 22) - 132, 12 if s is BattleScreen else 58)
	b.process_mode = Node.PROCESS_MODE_ALWAYS
	b.pressed.connect(func():
		if get_tree().paused:
			return
		if careful and not b.has_meta("sure"):
			b.set_meta("sure", true)
			b.text = "Leave? Click again"
			UI.set_button_color(b, UI.ORANGE)
			UI.solid_back(b, UI.ORANGE)
			get_tree().create_timer(3.0).timeout.connect(_unsure_back.bind(b))
			return
		show_map())
	add_child(b)
	back_b = b


func _unsure_back(b: Variant) -> void:
	if not is_instance_valid(b):
		return
	var bt := b as Button
	if bt != null and bt.has_meta("sure"):
		bt.remove_meta("sure")
		bt.text = "<  Galaxy map"
		UI.set_button_color(bt, UI.CYAN)
		UI.solid_back(bt, UI.CYAN)


func _process_back() -> void:
	if back_b != null and is_instance_valid(back_b):
		# (Dec 22) hidden while a window lies over the screen (it sat on their Close buttons)
		var shown := exit_menu == null and not _overlay_open()
		back_b.visible = shown
		if back_b.get_index() < get_child_count() - 1 and shown:
			move_child(back_b, -1)


## A full-screen window over the screen: the symbol legend, the lab, the field guide ...
func _overlay_open() -> bool:
	for c in get_children():
		if c == screen or c == back_b or c == ready_notice or c == pod_notice:
			continue
		var cc := c as Control
		if cc != null and cc.visible and cc.size.x >= 1000.0 and cc.size.y >= 600.0:
			return true
	if screen != null and is_instance_valid(screen):
		for c in screen.get_children():
			if c is GenmodLab or c is FieldGuide or c is FriendsScreen:
				return true
	return false


## "Who is playing?" - choose, make, rename or remove players (each has their own saved game)
func show_accounts() -> void:
	_doors(func() -> void:
		var s := AccountScreen.new()
		s.main = self
		_set_screen(s)
		Commission.warm_up(self))


## The steel doors between two pages (see Shutter)
var shutter: Shutter = null

func _doors(change: Callable) -> void:
	if shutter == null:
		shutter = Shutter.new()
		add_child(shutter)
	if screen == null:
		change.call()
	else:
		shutter.through(change)


func show_map() -> void:
	# already on the map but inside the ship: fly back out instead of rebuilding the map
	if screen is MapScreen:
		var ms := screen as MapScreen
		if ms.ship_state == "ship":
			ms.leave_ship()
		return
	_doors(_map_now)


func _map_now() -> void:
	var s := MapScreen.new()
	s.main = self
	_set_screen(s)


## The army lives in the ship next to the active planet: fly the camera into it
func show_army() -> void:
	if not (screen is MapScreen):
		_doors(func() -> void:
			_map_now()
			(screen as MapScreen).enter_ship())
		return
	var ms := screen as MapScreen
	if ms.ship_state == "map":
		ms.enter_ship()


func show_breed() -> void:
	if screen is BreedScreen:
		return
	_doors(func() -> void:
		var s := BreedScreen.new()
		s.main = self
		_set_screen(s))


## Fly down to a freed planet: explore the round world with the capsule (wildlife, objects, sites, quests)
func show_planet(n: int) -> void:
	if not Game.can_explore(n):
		return
	var s := ExploreScreen.new()
	s.main = self
	s.planet_n = n
	_set_screen(s)


## From one freed planet straight to another: a short travel cinematic, then the destination
## loads as the planet you explore (its saved state, your saved landing place)
func travel_to_planet(from_n: int, to_n: int) -> void:
	if not Game.can_develop(to_n):
		show_planet(from_n)
		return
	# (Dec 24: the flight between the planets is the loading screen: you see it from the cockpit)
	var s := ExploreScreen.new()
	s.main = self
	s.planet_n = to_n
	s.from_id = str(Game.planet(from_n)["id"])
	_set_screen(s)


## Test helper (F10, editor only): visits all planet surfaces and saves screenshots
## (whole planet from above, low flight, on foot, an animal, a construction site, sunset, night,
## sunrise) to user://screenshots/.
func _photo_tour() -> void:
	touring = true
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	for n in Game.SUN:
		var s := ExploreScreen.new()
		s.main = self
		s.planet_n = n
		s.tour = true
		_set_screen(s)
		await get_tree().create_timer(2.5).timeout
		for shot: String in ["orbit", "flight", "foot", "animal", "storm", "sunset", "night", "night_foot"]:
			if not is_instance_valid(s):
				break
			s.tour_view(shot)
			await get_tree().create_timer(0.9).timeout
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png("user://screenshots/%s_%s.png" % [Game.planet(n)["id"], shot])
			print("Tour screenshot: %s %s" % [Game.planet(n)["id"], shot])
	touring = false
	print("Tour finished")
	show_map()


## From a planet back up to the ship: the galaxy map
func return_to_ship() -> void:
	_map_now()
	var ms := screen as MapScreen
	if ms == null:
		return
	# (Dec 18) the planet (thousands of objects) is freed in these first frames: the screen stays
	# black for a moment, then fades in, and only then the flight into the ship starts - so it
	# runs smoothly instead of stopping and jumping
	var veil := ColorRect.new()
	veil.color = Color.BLACK
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	for i in 4:
		await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	var tw := veil.create_tween()
	tw.tween_property(veil, "color:a", 0.0, 0.5)
	tw.tween_callback(veil.queue_free)
	# (Dec 18: you arrive on the galaxy map - the army is one click away, "Army" in the top bar)


func _flash_note(text: String) -> void:
	var l := UI.label(text, 22, UI.GOLD)
	l.add_theme_color_override("font_shadow_color", Color.BLACK)
	l.position = Vector2(470, 660)
	add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)


## Preview of the new 3D creature designs (F6 / "New looks")
func show_creature_gallery() -> void:
	var s := CreatureGallery.new()
	s.main = self
	_set_screen(s)


func show_battle(n: int) -> void:
	_doors(func() -> void:
		var s := BattleScreen.new()
		s.main = self
		s.planet_n = n
		_set_screen(s))


## Top bar used by the map and the army screen
## What each page is for (the (i) button in the top bar)
const PAGE_INFO := {
	"map": ["Galaxy map", "Goal: free every planet from the Umbra, all the way to the Sun. A shadow has no light of its own: the Umbra live by standing between the worlds and the Sun. And they use the animals for what they can do.\n\nClick a planet to see it on the right. The next planet (gold) can be attacked: \"Free ...!\" starts the battle. On freed planets you land, catch animals with bio-orbs and build a shard mine.\n\nFusion: 3 animals of a planet become a creature with its element - at your capsule on the planet, or in the Fusion lab on the ship. If a fusion fails, the animals are lost - choose your shards back or one of the animals.\nShards (violet): made by the mines, spent on mine equipment, levels and fusions.\n\nCrew: your creatures. Hybreeding: combine two creatures into a hybrid."],
	"army": ["Crew", "All your creatures stand in the ship's hall. Click one to see it: its level, elements, animals, strengths.\n\nLevel up by feeding with shards: 4 feedings = 1 level (the price doubles every level). Breeding needs both parents at level %d.\n\nSell a creature you no longer need.\n\nNew creatures come from fusions (at the capsule or in the Fusion lab) and from hybreeding."],
	"breed": ["Hybreeding", "Pick parent 1 on the left and parent 2 on the right (both level %d or higher - lower creatures level up right here: \"Feed\" in the list or in the lab - 4 feedings = 1 level, paid with shards). The child gets all elements of both parents (up to %d) and their strengths, plus +%d%% health and attack per extra element. The parents stay in your crew.\n\nEach breeding uses hybreeding energy (you get some for every freed planet; selling a creature here gives more). Sometimes a copy of a parent hatches instead of a hybrid - higher levels give a better chance.\n\nOnly one creature grows at a time; it keeps growing while the game is closed."],
}


## The slim bar on top of every menu: where you can go (the page you are on is underlined),
## your money on the right. Everything else belongs to its page.
func make_top_bar(parent: Control, current: String) -> void:
	var back := ColorRect.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.size = Vector2(1280, 92)
	var gm := ShaderMaterial.new()
	gm.shader = ShaderStore.of("shader_type canvas_item; void fragment() { COLOR = vec4(0.045, 0.041, 0.036, 0.92 * pow(1.0 - UV.y, 0.9)); }")
	back.material = gm
	parent.add_child(back)
	var bar := HBoxContainer.new()
	bar.position = Vector2(22, 10)
	bar.add_theme_constant_override("separation", 4)
	parent.add_child(bar)
	var map_b := _tab("Galaxy", current == "map", "")
	map_b.pressed.connect(show_map)
	bar.add_child(map_b)
	var army_b := _tab("Crew", current == "army", "Your creatures, in the hall of your ship")
	if current == "map":
		top_map_b = map_b
		top_army_b = army_b
	army_b.pressed.connect(show_army)
	bar.add_child(army_b)
	var lab_b := _tab("Fusion lab", false, "3 animals of a planet become one fighting creature")
	lab_b.pressed.connect(open_lab)
	bar.add_child(lab_b)
	top_lab_b = lab_b
	var breed_b := _tab("Hybreeding", current == "breed", "Two creatures make a hybrid with the elements of both")
	breed_b.pressed.connect(show_breed)
	bar.add_child(breed_b)
	# glowing egg badge while a creature is ready to hatch (same state as the message)
	var badge := Control.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size = Vector2(26, 26)
	badge.position = Vector2(114, -4)
	badge.draw.connect(func():
		if Game.is_ready_to_hatch():
			Art.draw_icon(badge, "egg", Vector2(13, 13), 10.0, Color.WHITE, t))
	breed_b.add_child(badge)
	top_breed_badge = badge
	var ord_b := _tab("Orders", false, "Ration card, today's orders, wanted animals and the programme - all of it pays shards")
	ord_b.pressed.connect(open_orders)
	bar.add_child(ord_b)
	top_orders_b = ord_b
	var fr_b := _tab("Friends", false, "Torches, friendly fights and messages")
	fr_b.pressed.connect(show_friends)
	bar.add_child(fr_b)
	top_friends_b = fr_b
	var sym_b := _tab("Elements", false, "What the symbols of the elements mean")
	sym_b.pressed.connect(show_legend)
	bar.add_child(sym_b)
	# the page's own (i): what this page is for and how it works
	if PAGE_INFO.has(current):
		var pi: Array = PAGE_INFO[current]
		var txt := str(pi[1])
		if current == "army":
			txt = txt % Game.BREED_MIN_LEVEL
		elif current == "breed":
			txt = txt % [Game.BREED_MIN_LEVEL, Game.MAX_ELEMENTS, int(Game.ELEMENT_BONUS * 100)]
		var ib := UI.info_button(str(pi[0]), txt, UI.GOLD)
		ib.custom_minimum_size = Vector2(26, 26)
		var holder := CenterContainer.new()
		holder.custom_minimum_size = Vector2(40, 0)
		holder.add_child(ib)
		bar.add_child(holder)
	top_info = UI.label("", 13, UI.SOFT)
	top_info.position = Vector2(860, 44)
	top_info.size = Vector2(400, 20)
	top_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(top_info)
	if current == "map":
		# the next step: one line, bottom left, always what to do now
		var sp := UI.panel(UI.GOLD)
		sp.position = Vector2(24, 82)
		sp.custom_minimum_size = Vector2(300, 0)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(sp)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 0)
		sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.add_child(sv)
		sv.add_child(UI.caption("Next step", UI.GOLD))
		top_step = UI.wrap_label("", 15, UI.TEXT, 268)
		top_step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sv.add_child(top_step)
		top_step.set_meta("box", sp)
	# currencies, top right
	var money := Control.new()
	money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(money)
	var row: Array = UI.currency_row(22.0, 19)
	parent.add_child(row[0])
	UI.pin_top_right(row[0], 24.0, 12.0)
	top_coins = row[1]
	top_gems = row[2]
	top_shards = row[3]
	_update_top()


## A page name in the top bar: plain text, underlined where you are
func _tab(text: String, here: bool, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UI.head_font())
	b.add_theme_font_size_override("font_size", 20)
	b.disabled = here
	b.set_meta("here", here)
	for st: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := UI.style(Color(1, 1, 1, 0.07) if st == "hover" else Color(1, 1, 1, 0.0), Color.TRANSPARENT, 8, 0)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 6
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color(UI.TEXT, 0.72))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", UI.GOLD)
	b.add_theme_color_override("font_disabled_color", Color.WHITE)
	b.draw.connect(func() -> void:
		if b.disabled:
			b.draw_rect(Rect2(14.0, b.size.y - 3.0, b.size.x - 28.0, 3.0), UI.GOLD))
	return b


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_F11 or (UI.mac and k.meta_pressed and k.physical_keycode == KEY_F):
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
	# Backspace = the back button (also on a planet, where the mouse steers the view)
	elif k.physical_keycode == KEY_BACKSPACE and screen is MapScreen and (screen as MapScreen).ship_state == "ship" \
			and not get_tree().paused:
		(screen as MapScreen).leave_ship()
		get_viewport().set_input_as_handled()
	elif k.physical_keycode == KEY_BACKSPACE and screen is BreedScreen and not get_tree().paused \
			and not (get_viewport().gui_get_focus_owner() is LineEdit):
		show_map()
		get_viewport().set_input_as_handled()
	elif k.physical_keycode == KEY_BACKSPACE and back_b != null and is_instance_valid(back_b) and back_b.visible \
			and not (get_viewport().gui_get_focus_owner() is LineEdit) and not get_tree().paused:
		back_b.pressed.emit()
		get_viewport().set_input_as_handled()
	# TEST ONLY (only when started from the Godot editor): F9 gives 10 gems, because gems can't be earned yet
	elif k.physical_keycode == KEY_F6 and not touring and Game.dev:
		show_creature_gallery()
		get_viewport().set_input_as_handled()
	elif k.physical_keycode == KEY_F9 and OS.is_debug_build() and Game.dev:
		Game.add_reward({"gems": 10})
		get_viewport().set_input_as_handled()
	# TEST ONLY: F10 lands on every planet once and saves screenshots to user://screenshots
	elif k.physical_keycode == KEY_F10 and OS.is_debug_build() and not touring and Game.dev:
		get_viewport().set_input_as_handled()
		_photo_tour()
	# Shift+Tab in either order (Shift first or Tab first), or Esc
	elif (k.physical_keycode == KEY_TAB and (k.shift_pressed or Input.is_physical_key_pressed(KEY_SHIFT))) \
			or (k.physical_keycode == KEY_SHIFT and Input.is_physical_key_pressed(KEY_TAB)) \
			or k.physical_keycode == KEY_ESCAPE:
		toggle_exit_menu()
		get_viewport().set_input_as_handled()


func _toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


## Shift+Tab: pause menu (continue, galaxy map, fullscreen, quit). The game is paused while it is open.
func toggle_exit_menu() -> void:
	if exit_menu != null:
		exit_menu.queue_free()
		exit_menu = null
		get_tree().paused = false
		return
	get_tree().paused = true
	var dim := ColorRect.new()
	dim.process_mode = Node.PROCESS_MODE_ALWAYS
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the game stays visible behind it, darker towards the menu
	var gm := ShaderMaterial.new()
	gm.shader = ShaderStore.of("shader_type canvas_item; void fragment() { COLOR = vec4(0.012, 0.02, 0.035, mix(0.96, 0.45, smoothstep(0.18, 0.75, UV.x))); }")
	dim.material = gm
	add_child(dim)
	exit_menu = dim
	var vb := VBoxContainer.new()
	vb.position = Vector2(96, 132)
	vb.add_theme_constant_override("separation", 6)
	dim.add_child(vb)
	var who := Game.current_user()
	vb.add_child(UI.caption("Paused  ·  %s" % str(who.get("name", "?")), UI.GOLD))
	var title := UI.label("SUNWARD", 46, UI.TEXT)
	title.add_theme_font_override("font", UI.bold_font())
	vb.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 16)
	vb.add_child(gap)
	var cont := _menu_line("Continue")
	cont.add_theme_color_override("font_color", UI.GOLD)
	cont.pressed.connect(toggle_exit_menu)
	vb.add_child(cont)
	var map_b := _menu_line("Galaxy map")
	map_b.pressed.connect(func():
		toggle_exit_menu()
		show_map())
	vb.add_child(map_b)
	var full_b := _menu_line("Fullscreen on / off")
	full_b.pressed.connect(_toggle_fullscreen)
	vb.add_child(full_b)
	var sw_b := _menu_line("Switch player")
	sw_b.pressed.connect(func():
		Game.save_game()
		toggle_exit_menu()
		show_accounts())
	vb.add_child(sw_b)
	# (Dec 25) how loud: music, sounds, the planet around you
	var mix := VBoxContainer.new()
	mix.position = Vector2(760, 250)
	mix.add_theme_constant_override("separation", 14)
	dim.add_child(mix)
	mix.add_child(UI.caption("Sound  ·  ЗВУК", UI.GOLD))
	for q: Array in [["music", "Music"], ["sfx", "Sounds"], ["ambient", "Surroundings"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		mix.add_child(row)
		var nl := UI.label(str(q[1]), 18, UI.TEXT)
		nl.custom_minimum_size = Vector2(140, 0)
		row.add_child(nl)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = float(Snd.vol[q[0]])
		sl.custom_minimum_size = Vector2(220, 28)
		sl.focus_mode = Control.FOCUS_NONE
		row.add_child(sl)
		var pl := UI.label("%d %%" % int(round(sl.value * 100.0)), 16, UI.SOFT)
		row.add_child(pl)
		var kind := str(q[0])
		sl.value_changed.connect(func(v: float) -> void:
			Snd.set_volume(kind, v)
			pl.text = "%d %%" % int(round(v * 100.0))
			if kind == "sfx":
				Snd.ui("tab", 0.8))
	# (Dec 25) the picture
	mix.add_child(UI.caption("Picture  ·  ИЗОБРАЖЕНИЕ", UI.GOLD))
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 10)
	mix.add_child(pr)
	var pick: Array = []
	for q2: Array in [["sharp", "Sharp", "Full resolution; 60 pictures per second if your computer can, otherwise an even 30"], ["fluid", "Fluid", "60 pictures per second first; the 3D picture is drawn coarser for it"]]:
		var pb := UI.button(str(q2[1]), UI.GOLD if (Gfx.sharp() == (q2[0] == "sharp")) else UI.GREY.lightened(0.4), Vector2(150, 42), 16)
		pb.tooltip_text = str(q2[2])
		pick.append(pb)
		pr.add_child(pb)
		pb.pressed.connect(func() -> void:
			Gfx.choose(str(q2[0]))
			UI.set_button_color(pick[0], UI.GOLD if Gfx.sharp() else UI.GREY.lightened(0.4))
			UI.set_button_color(pick[1], UI.GREY.lightened(0.4) if Gfx.sharp() else UI.GOLD)
			if screen is ExploreScreen:
				(screen as ExploreScreen).picture_changed())
	var new_b := _menu_line("Start over")
	new_b.pressed.connect(func():
		if not new_b.has_meta("sure"):
			new_b.set_meta("sure", true)
			new_b.text = "Really? Everything of %s is lost - click again" % str(who.get("name", "?"))
			new_b.add_theme_color_override("font_color", UI.RED)
			return
		Game.reset_game()
		toggle_exit_menu()
		show_map())
	vb.add_child(new_b)
	var quit_b := _menu_line("Save and quit")
	quit_b.pressed.connect(func():
		Game.save_game()
		get_tree().quit())
	vb.add_child(quit_b)
	var hint := UI.label(UI.keys("Esc closes this menu  ·  F11 fullscreen  ·  a battle in progress waits"), 13, UI.SOFT)
	hint.position = Vector2(110, 664)
	dim.add_child(hint)


func _menu_line(text: String) -> Button:
	var b := _tab(text, false, "")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(420, 50)
	b.add_theme_font_size_override("font_size", 26)
	return b


## (Dec 24) The film over all flat pages: faded colours, a breath of grain (on a planet and in the
## cockpit the 3D picture itself goes through the same film, see Retro.grade)
var film: ColorRect

func _film() -> void:
	if film == null:
		var l := CanvasLayer.new()
		l.layer = 95
		add_child(l)
		film = Retro.film(l)
	film.visible = is_instance_valid(screen) and not (screen is ExploreScreen)


func _process(delta: float) -> void:
	_film()
	t += delta
	if is_instance_valid(screen):
		var ms := screen as MapScreen
		Prof.page(str(screen.get_script().get_global_name()) + (" " + ms.ship_state if ms != null and ms.ship_state != "map" else "") + (" creature" if ms != null and ms.interior != null and ms.interior.stage != null else ""))
	_process_back()
	_check_pods()
	_check_ready_notice()
	_order_news()
	if is_instance_valid(top_breed_badge):
		top_breed_badge.queue_redraw()
	if is_instance_valid(top_info):
		_update_top()


func _update_top() -> void:
	var txt := ""
	# on the galaxy map the buttons depend on where the camera is
	if screen is MapScreen and is_instance_valid(top_map_b):
		var st: String = (screen as MapScreen).ship_state
		top_map_b.disabled = st != "ship"
		top_army_b.disabled = st != "map"
		# (Dec 22) the "Next:" line belongs to the map - in the ship it lay over the hall's header
		if is_instance_valid(top_step):
			(top_step.get_meta("box") as Control).visible = st == "map"
	if is_instance_valid(top_coins):
		top_coins.text = str(Game.coins)
		top_gems.text = str(Game.gems)
		top_shards.text = Game.shards_text()
	if Game.is_breeding():
		txt += "Egg  %s" % (Game.time_text(Game.breeding_left()) if not Game.is_ready_to_hatch() else "ready to hatch")
	top_info.text = txt
	if is_instance_valid(top_lab_b):
		var waiting := 0
		for n in range(0, mini(Game.conquered, Game.SUN - 1) + 1):
			waiting += Game.sample_count(str(Game.planet(n)["id"]))
		var lt := "Fusion lab  %d" % waiting if waiting > 0 else ("Fusion lab  ready!" if bool(Game.genmod_job.get("done", false)) else "Fusion lab")
		if top_lab_b.text != lt:
			top_lab_b.text = lt
	if is_instance_valid(top_orders_b) and int(t) != int(t - get_process_delta_time()):
		var ow := Orders.waiting()
		var ot := "Orders  %d" % ow if ow > 0 else "Orders"
		if top_orders_b.text != ot:
			top_orders_b.text = ot
		var fw := (Radio.st()["asks"] as Array).size()
		var ft := "Friends  %d" % fw if fw > 0 else "Friends"
		if is_instance_valid(top_friends_b) and top_friends_b.text != ft:
			top_friends_b.text = ft
	if is_instance_valid(top_step) and int(t * 2.0) != int((t - get_process_delta_time()) * 2.0):
		top_step.text = Game.next_step("")


# ---------------------------------------------------------------- new creatures in pods (Dec 21)
## A creature from the fusion lab arrives in a pod. On the galaxy map a glowing notice appears:
## "A new creature is waiting!" - click it, then click the pod until it cracks open, and the
## creature jumps out and joins your army.
var pod_notice: Control = null
var pod_open: Control = null


func _check_pods() -> void:
	var want := not Game.pods.is_empty() and screen is MapScreen and pod_open == null and exit_menu == null
	if want and not is_instance_valid(pod_notice):
		_show_pod_notice()
	elif not want and is_instance_valid(pod_notice):
		pod_notice.queue_free()
		pod_notice = null


func _show_pod_notice() -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(520, 96)
	b.size = Vector2(520, 96)
	b.position = Vector2(640 - 260, 610)
	b.pivot_offset = Vector2(260, 48)
	add_child(b)
	pod_notice = b
	var n := Game.pods.size()
	b.draw.connect(func():
		var pulse := 0.5 + 0.5 * sin(t * 4.0)
		var sbx := StyleBoxFlat.new()
		sbx.bg_color = Color(0.083, 0.077, 0.069, 0.92)
		sbx.border_color = UI.PINK.lerp(Color.WHITE, pulse * 0.4)
		sbx.set_border_width_all(3)
		sbx.set_corner_radius_all(14)
		sbx.shadow_color = Color(1.0, 0.4, 0.85, 0.35 + 0.3 * pulse)
		sbx.shadow_size = 10 + int(pulse * 8.0)
		b.draw_style_box(sbx, Rect2(Vector2.ZERO, b.size))
		HatchScreen.draw_pod(b, Vector2(58, 48), 34.0, t)
		var f := UI.head_font()
		b.draw_string(f, Vector2(108, 40), "A new creature is waiting in its pod!" if n == 1 else "%d new creatures are waiting in their pods!" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		b.draw_string(f, Vector2(108, 70), "Click to crack it open", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.GOLD.lerp(Color.WHITE, pulse * 0.5)))
	var tw := b.create_tween().set_loops()
	tw.tween_callback(b.queue_redraw).set_delay(0.03)
	b.pressed.connect(func():
		if Game.pods.is_empty():
			return
		b.queue_free()
		pod_notice = null
		_open_pod(Game.pods[0]))
	b.scale = Vector2(0.2, 0.2)
	b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A hybrid of the hybreeding lab hatches: the same big moment
func show_hatch(u: Dictionary) -> void:
	var h := HatchScreen.new()
	h.u = u
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(h)


func _open_pod(u: Dictionary) -> void:
	var h := HatchScreen.new()
	h.u = u
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(h)
	pod_open = h
	# (the galaxy map sleeps meanwhile - it would be drawn for nothing)
	var below := screen
	below.visible = false
	below.process_mode = Node.PROCESS_MODE_DISABLED
	h.tree_exited.connect(func():
		pod_open = null
		if is_instance_valid(below):
			below.visible = true
			below.process_mode = Node.PROCESS_MODE_INHERIT
		# (the last one is open: straight into the ship, to the army - the new creature is there)
		if Game.pods.is_empty() and is_inside_tree() and screen is MapScreen:
			show_army.call_deferred())


## (Dec 21) The fusion lab from the top bar: the planet with the most animals waiting (or the one
## whose fusion is in the tank, or the newest freed planet)
func open_lab() -> void:
	var best := str(Game.planet(mini(Game.conquered, Game.SUN - 1))["id"])
	if not Game.genmod_job.is_empty():
		best = str(Game.genmod_job["pid"])
	else:
		var most := 0
		for n in range(0, mini(Game.conquered, Game.SUN - 1) + 1):
			var pid := str(Game.planet(n)["id"])
			if Game.sample_count(pid) > most:
				most = Game.sample_count(pid)
				best = pid
	if screen != null:
		GenmodLab.open(screen, best)


## Something on the board is finished: a slip of paper comes in at the top right
func _order_news() -> void:
	for q: Array in Orders.news():
		Snd.ui("order_done", 0.8)
		_slip("Done  ·  %d shards on the board%s" % [int(q[1]), " (J)" if screen is ExploreScreen else ""], str(q[0]), true)


## News from your friends: a slip of paper - or a line on their page if that is open (there a slip would lie on the buttons)
func _radio_news(title: String, text: String) -> void:
	if screen != null and is_instance_valid(screen):
		for c in screen.get_children():
			if c is FriendsScreen:
				(c as FriendsScreen).told(title, text)
				return
	_slip(title, text)


## A slip of paper at the top right: orders that are done, news from your friends
func _slip(title: String, text: String, quiet := false) -> void:
	if not quiet:
		Snd.ui("order_done", 0.6, 1.2)
	var tag := PanelContainer.new()
	UI.paper(tag, func() -> Array: return [0, UI.INK_RED], 10.0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	tag.add_child(vb)
	vb.add_child(UI.label(title, 14, UI.INK_RED))
	vb.add_child(UI.wrap_label(text, 14, UI.INK, 280))
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag)
	# (under the ones that are still there: some have two lines)
	var y := 150.0
	for t: PanelContainer in _slips:
		y = maxf(y, t.position.y + maxf(t.size.y, t.get_combined_minimum_size().y) + 4.0)
	tag.position = Vector2(1300, y if y < 560.0 else 150.0)
	_slips.append(tag)
	# (long news are wider: everything stays on the screen)
	var x := minf(960.0, 1264.0 - tag.get_combined_minimum_size().x)
	var tw := tag.create_tween()
	tw.tween_property(tag, "position:x", x, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(4.0)
	tw.tween_property(tag, "position:x", 1300.0, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_callback(func() -> void:
		_slips.erase(tag)
		tag.queue_free())
var _slips: Array[PanelContainer] = []


## (Dec 25) The board with everything that pays shards
func open_orders() -> void:
	if screen != null:
		Snd.ui("paper", 0.7)
		OrdersBoard.open(screen, str(Game.planet(mini(Game.conquered, Game.SUN - 1))["id"]))


## (Dec 30) The friends' page lies over the galaxy map
func show_friends() -> void:
	if screen is MapScreen or screen is BreedScreen:
		Snd.ui("paper", 0.7)
		FriendsScreen.open(screen, self)
		return
	_doors(func() -> void:
		_map_now()
		FriendsScreen.open(screen, self))


## Against the team of a friend: it is fetched first. failed(text) if that does not work
func show_duel(code: String, failed: Callable = Callable()) -> void:
	Radio.me.ask("get_army", {"code": code}, func(d: Dictionary) -> void:
		var army: Array = []
		var taken := {}
		if not d.has("error") and typeof(d.get("army")) == TYPE_ARRAY:
			for v: Variant in (d["army"] as Array).slice(0, Radio.TEAM):
				var u := Radio.unit_in(v, -2000 - army.size())
				var c: Variant = v.get("cell") if typeof(v) == TYPE_DICTIONARY else null
				if u.is_empty() or typeof(c) != TYPE_ARRAY or c.size() != 2:
					continue
				# (their half of the board, seen from the other side)
				var cell := Vector2i(Game.BOARD_COLS - 1 - clampi(Radio._int(c[0]), 0, Game.BOARD_COLS - 1),
					clampi(Game.BOARD_ROWS - 1 - Radio._int(c[1]), 0, Game.BOARD_ROWS / 2 - 1))
				if not taken.has(cell):
					taken[cell] = true
					army.append([u, cell])
		if army.is_empty():
			if failed.is_valid():
				failed.call(str(d.get("text", "This team could not be read.")))
			return
		var nm := Radio._word(d.get("name", "?"), 16)
		var deep := mini(mini(Game.conquered, clampi(Radio._int(d.get("freed", 0)), 0, Game.SUN)), Game.SUN - 1)
		var where := absi(hash(Time.get_date_string_from_system(true) + code)) % (deep + 1)
		_friendly({"mode": "fight", "code": code, "name": nm, "army": army}, where))


## Choose the team that stands ready for your friends
func show_station() -> void:
	_friendly({"mode": "station"}, mini(Game.conquered, Game.SUN - 1))


func _friendly(what: Dictionary, where: int) -> void:
	_doors(func() -> void:
		var s := BattleScreen.new()
		s.main = self
		s.planet_n = where
		s.duel = what
		_set_screen(s))


## Window that explains every strength symbol, sorted by planet
func show_legend() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := UI.panel(UI.ORANGE)
	p.position = Vector2(90, 40)
	p.custom_minimum_size = Vector2(1100, 640)
	p.size = Vector2(1100, 640)
	dim.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := UI.label("Elements, strengths & levels", 26, UI.ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UI.button("Close", UI.ORANGE, Vector2(110, 40))
	close.pressed.connect(dim.queue_free)
	head.add_child(close)
	vb.add_child(UI.wrap_label("Every planet has one element, and every element one strength. A creature has the strengths of all its elements (up to %d). They grow with its level: x1.5 from level 4, x2 from level 7." % Game.MAX_ELEMENTS, 15, UI.SOFT, 1050))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	vb.add_child(grid)
	for pl: Dictionary in Game.PLANETS:
		var col := Color(pl["accent"]).lerp(UI.TEXT, 0.25)
		var card := PanelContainer.new()
		var cs := UI.card()
		cs.set_content_margin_all(12)
		cs.bg_color = Color(col, 0.07)
		card.add_theme_stylebox_override("panel", cs)
		card.custom_minimum_size = Vector2(348, 150)
		grid.add_child(card)
		card.draw.connect(func():
			for q in 7:
				card.draw_circle(Vector2(64, 75), 70.0 - q * 8.5, Color(col, 0.032)))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		card.add_child(hb)
		hb.add_child(Icons.view(str(pl["id"]), 104.0))
		var tx := VBoxContainer.new()
		tx.add_theme_constant_override("separation", 1)
		tx.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_child(tx)
		tx.add_child(UI.label(str(pl["name"]), 21, col))
		tx.add_child(UI.caption(str(pl["species"])))
		var st: Dictionary = Game.STRENGTHS[str(pl["strength"])]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 7)
		tx.add_child(row)
		row.add_child(UI.strength_icon(str(pl["strength"]), 30.0))
		row.add_child(UI.label(str(st["name"]), 16, UI.TEXT))
		tx.add_child(UI.wrap_label(str(st["desc"]), 13, UI.SOFT, 200))


func _exit_tree() -> void:
	Cockpit.drop()
