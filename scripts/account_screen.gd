class_name AccountScreen
extends Control
## "Who is playing?" - the first screen. Every player has their own saved game (no passwords).
## Pick a player to continue their game, make a new player (starts a new game), rename or
## remove players. Also reachable from the pause menu ("Switch player").

var main: Node
var t := 0.0
var list_box: VBoxContainer
var name_edit: LineEdit
var stars: Array = []
var note: Label



func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# (Dec 24) the title page: the big mosaic from the hall of the ship, a lamp follows the mouse
	# over its stones. On the left the name of the game and who plays.
	var mo := Mosaic.new()
	add_child(mo)
	mo.mat.set_shader_parameter("shade", 0.93)
	var vb := VBoxContainer.new()
	vb.position = Vector2(84, 74)
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)
	var title := UI.label("SUNWARD", 74, UI.TEXT)
	title.add_theme_font_override("font", UI.bold_font())
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 4)
	vb.add_child(title)
	# a red strip under it, as on the spines of old books
	var strip := Control.new()
	strip.custom_minimum_size = Vector2(440, 30)
	Retro.back(strip, func() -> Array: return [Retro.ENAMELLED, 0, Retro.RED])
	var sl := UI.label("К СОЛНЦУ", 15, Color("#f3e8cf"))
	sl.add_theme_font_override("font", UI.bold_font())
	sl.position = Vector2(14, 3)
	strip.add_child(sl)
	var sr := UI.label("SPACE FLIGHT 01", 13, Color("#f3e8cf"))
	sr.add_theme_font_override("font", UI.narrow_font())
	sr.position = Vector2(326, 5)
	strip.add_child(sr)
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vb.add_child(strip)
	vb.add_child(UI.label("Eight worlds are dark. Bring back the light.", 19, UI.SOFT))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	vb.add_child(gap)
	vb.add_child(UI.caption("Who is playing?", UI.GOLD))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 8)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list_box)
	vb.add_child(UI.caption("New player"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Name"
	name_edit.max_length = 20
	name_edit.custom_minimum_size = Vector2(320, 46)
	name_edit.add_theme_font_size_override("font_size", UI.fs(17))
	name_edit.add_theme_stylebox_override("normal", UI.style(Color(0.105, 0.098, 0.088, 0.92), UI.LINE, 8, 1))
	name_edit.add_theme_stylebox_override("focus", UI.style(Color(0.150, 0.140, 0.126, 0.94), Color(UI.GOLD, 0.8), 8, 1))
	name_edit.text_submitted.connect(func(_txt: String): _create())
	row.add_child(name_edit)
	var create := UI.button("Create and play", UI.GREEN, Vector2(204, 46), 16)
	create.pressed.connect(_create)
	row.add_child(create)
	note = UI.label("", 14, UI.ORANGE)
	vb.add_child(note)
	if Prologue.there():
		var film := UI.button("Watch the prologue", UI.ORANGE, Vector2(204, 38), 14)
		film.position = Vector2(1280 - 204 - 28, 720 - 38 - 24)
		film.pressed.connect(func() -> void: Prologue.play(main))
		add_child(film)
	_version()
	_fill()


## (Dec 30) Which version this is - and the way to the website if there is a newer one
func _version() -> void:
	var l := UI.label("Version %s" % ProjectSettings.get_setting("application/config/version", "?"), 13, Color(UI.SOFT, 0.8))
	l.position = Vector2(1280 - 28 - 240, 18)
	l.size.x = 240
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(l)
	if Radio.me == null:
		return
	var show_it := func() -> void:
		var v := Radio.me.update()
		if v == "" or l.has_meta("told"):
			return
		l.set_meta("told", true)
		var b := UI.primary("Version %s is out: get it" % v, UI.GOLD, Vector2(300, 40), 15)
		b.position = Vector2(1280 - 204 - 28 - 312, 720 - 40 - 23)
		b.pressed.connect(func() -> void: OS.shell_open(Radio.SITE))
		add_child(b)
	Radio.me.updated.connect(show_it)
	show_it.call()


func _fill() -> void:
	for c in list_box.get_children():
		c.queue_free()
	var sorted: Array = Game.users.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["last"]) > float(b["last"]))
	for u: Dictionary in sorted:
		list_box.add_child(_card(u))


func _card(u: Dictionary) -> Control:
	var id := str(u["id"])
	var current := id == Game.user_id
	var p := PanelContainer.new()
	var em := StyleBoxEmpty.new()
	em.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", em)
	Retro.back(p, func() -> Array: return [Retro.CARD, 1 if current else 0, UI.GOLD.darkened(0.15)])
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	var col := Retro.film_color(Color.from_hsv(float(absi(hash(str(u["name"]))) % 360) / 360.0, 0.50, 0.85))
	var av := Control.new()
	av.custom_minimum_size = Vector2(56, 56)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var initial := str(u["name"]).substr(0, 1).to_upper()
	av.draw.connect(func():
		av.draw_circle(Vector2(28, 28), 26.0, col.darkened(0.45))
		av.draw_arc(Vector2(28, 28), 26.0, 0.0, TAU, 32, col, 3.0)
		av.draw_string(UI.bold_font(), Vector2(10, 40), initial, HORIZONTAL_ALIGNMENT_CENTER, 36, 28, col.lightened(0.3)))
	hb.add_child(av)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(info)
	var name_l := UI.label(str(u["name"]) + "", 20, UI.GOLD if current else UI.TEXT)
	info.add_child(name_l)
	var sm := Game.user_summary(id)
	var txt := "New game" if bool(sm["new"]) else "Freed %d planets  ·  Crew %d  ·  %d coins" % [int(sm["freed"]), int(sm["crew"]), int(sm["coins"])]
	if float(u["last"]) > 0.0:
		txt += "  ·  " + Time.get_date_string_from_unix_time(int(float(u["last"])))
	info.add_child(UI.label(txt, 14, UI.SOFT))
	if bool(sm["done"]) and Prologue.there("epilogue"):
		# (whoever has freed the Sun can see the end again)
		var end := UI.button("The ending", UI.ORANGE, Vector2(112, 44), 14)
		end.tooltip_text = "The film of the Sun being freed, once more"
		end.pressed.connect(func() -> void: Prologue.play(main, Callable(), "epilogue"))
		hb.add_child(end)
	var play := (UI.primary("Play", UI.GOLD, Vector2(92, 44), 17) if current else UI.button("Play", UI.GOLD, Vector2(92, 44), 17))
	play.pressed.connect(func(): _play(id))
	hb.add_child(play)
	var ren := UI.button("Name", UI.CYAN, Vector2(66, 44), 14)
	ren.tooltip_text = "Change the name"
	ren.pressed.connect(func(): _rename(info, name_l, id))
	hb.add_child(ren)
	var del := UI.button("x", UI.RED, Vector2(40, 44), 15)
	del.disabled = current or Game.users.size() <= 1
	del.tooltip_text = "Removes this player and their saved game" if not del.disabled else "The last player can't be removed here"
	del.pressed.connect(func():
		if not del.has_meta("sure"):
			del.set_meta("sure", true)
			del.text = "Sure?"
			return
		Game.delete_user(id)
		_fill())
	hb.add_child(del)
	return p


func _rename(info: VBoxContainer, name_l: Label, id: String) -> void:
	if info.has_meta("editing"):
		return
	info.set_meta("editing", true)
	name_l.visible = false
	var ed := LineEdit.new()
	ed.text = str(Game.user_by_id(id)["name"])
	ed.max_length = 20
	ed.custom_minimum_size = Vector2(220, 36)
	ed.add_theme_font_size_override("font_size", UI.fs(17))
	info.add_child(ed)
	info.move_child(ed, 0)
	ed.grab_focus()
	ed.select_all()
	ed.text_submitted.connect(func(_txt: String): _rename_done(ed, id))
	ed.focus_exited.connect(func(): _rename_done(ed, id))


func _rename_done(ed: LineEdit, id: String) -> void:
	if not is_instance_valid(ed) or ed.has_meta("done"):
		return
	var txt := ed.text.strip_edges()
	var other := Game.user_named(txt)
	if not other.is_empty() and str(other["id"]) != id:
		note.text = "There is already a player called %s." % txt
		return
	ed.set_meta("done", true)
	Game.rename_user(id, txt)
	note.text = ""
	_fill.call_deferred()


func _play(id: String) -> void:
	Game.switch_user(id)
	main.show_map()


func _create() -> void:
	var nm := name_edit.text.strip_edges()
	if nm.is_empty():
		note.text = "Type a name first."
		name_edit.grab_focus()
		return
	Game.create_user(nm)
	Prologue.play(main, main._map_now)
