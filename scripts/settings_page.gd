class_name SettingsPage
extends VBoxContainer
## The right half of the pause menu: sound, picture, mouse and keys, the saved games, help.

const TABS := [["sound", "Sound & picture"], ["keys", "Mouse & keys"], ["saves", "Saved games"], ["help", "Help"]]
const ISSUES := "https://github.com/Codosaurus2008/EINF_GAME/issues/new"
static var tab := "sound"
var main: Variant = null
var body: VBoxContainer
var tabs: Array = []
var waiting := ""                 # the action that gets a new key
var note: Label


func _init(the_main: Variant) -> void:
	main = the_main
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(540, 0)


func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	for q: Array in TABS:
		var b := UI.button(str(q[1]), UI.GREY.lightened(0.4), Vector2(128, 38), 14)
		b.pressed.connect(func() -> void:
			tab = str(q[0])
			waiting = ""
			_fill())
		row.add_child(b)
		tabs.append(b)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	add_child(body)
	_fill()


func _fill() -> void:
	for i in TABS.size():
		UI.set_button_color(tabs[i], UI.GOLD if TABS[i][0] == tab else UI.GREY.lightened(0.4))
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	body.add_theme_constant_override("separation", 8 if tab == "keys" else 12)
	match tab:
		"sound":
			_sound()
		"keys":
			_keys()
		"saves":
			_saves()
		_:
			_help()


func _slider(text: String, lo: float, hi: float, value: float, done: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var nl := UI.label(text, 17, UI.TEXT)
	nl.custom_minimum_size = Vector2(150, 0)
	row.add_child(nl)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size = Vector2(240, 28)
	sl.focus_mode = Control.FOCUS_NONE
	row.add_child(sl)
	var pl := UI.label("%d %%" % int(round(value * 100.0)), 16, UI.SOFT)
	row.add_child(pl)
	sl.value_changed.connect(func(v: float) -> void:
		pl.text = "%d %%" % int(round(v * 100.0))
		done.call(v))


## Two buttons, one of them is on
func _choice(opts: Array, is_on: Callable, pick: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var bs: Array = []
	for o: Array in opts:
		var b := UI.button(str(o[1]), UI.GOLD if is_on.call(o[0]) else UI.GREY.lightened(0.4), Vector2(170, 40), 15)
		b.tooltip_text = str(o[2])
		bs.append(b)
		row.add_child(b)
		b.pressed.connect(func() -> void:
			pick.call(o[0])
			for i in bs.size():
				UI.set_button_color(bs[i], UI.GOLD if is_on.call(opts[i][0]) else UI.GREY.lightened(0.4)))


# ------------------------------------------------------------------ sound and picture
func _sound() -> void:
	body.add_child(UI.caption("Sound  ·  ЗВУК", UI.GOLD))
	for q: Array in [["music", "Music"], ["sfx", "Sounds"], ["ambient", "Surroundings"]]:
		var kind := str(q[0])
		_slider(str(q[1]), 0.0, 1.0, float(Snd.vol[kind]), func(v: float) -> void:
			Snd.set_volume(kind, v)
			if kind == "sfx":
				Snd.ui("tab", 0.8))
	body.add_child(UI.caption("Picture  ·  ИЗОБРАЖЕНИЕ", UI.GOLD))
	_choice([["sharp", "Sharp", "Full resolution; 60 pictures per second if your computer can, otherwise an even 30"],
		["fluid", "Fluid", "60 pictures per second first; the 3D picture is drawn coarser for it"]],
		func(o: String) -> bool: return Gfx.sharp() == (o == "sharp"),
		func(o: String) -> void:
			Gfx.choose(o)
			if main != null and main.screen is ExploreScreen:
				(main.screen as ExploreScreen).picture_changed())


# ------------------------------------------------------------------ mouse and keys
func _keys() -> void:
	Prefs.setup()
	body.add_child(UI.caption("Mouse  ·  МЫШЬ", UI.GOLD))
	_slider("Speed", 0.2, 3.0, Prefs.mouse, func(v: float) -> void:
		Prefs.mouse = v
		Prefs.save())
	_choice([["n", "Up is up", "Push the mouse away from you: you look up"], ["i", "Up is down", "As in an aeroplane: push the mouse away and you look down"]],
		func(o: String) -> bool: return Prefs.invert == (o == "i"),
		func(o: String) -> void:
			Prefs.invert = o == "i"
			Prefs.save())
	body.add_child(UI.caption("Aiming in battles  ·  ПРИЦЕЛ", UI.GOLD))
	_choice([["auto", "By itself", "Your creature aims for you: you run and press attack"], ["hand", "By hand", "You aim with the mouse"]],
		func(o: String) -> bool: return Prefs.by_hand == (o == "hand"),
		func(o: String) -> void:
			Prefs.by_hand = o == "hand"
			Prefs.save())
	body.add_child(UI.caption("Keys  ·  КЛАВИШИ", UI.GOLD))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	body.add_child(grid)
	for a: Array in Prefs.ACTIONS:
		var id := str(a[0])
		var l := UI.label(str(a[1]), 15, UI.TEXT)
		l.custom_minimum_size = Vector2(150, 0)
		grid.add_child(l)
		var b := UI.button("press a key" if waiting == id else Prefs.name_of(id), UI.GOLD if waiting == id else UI.CYAN, Vector2(104, 34), 14)
		b.pressed.connect(func() -> void:
			waiting = id
			_fill())
		grid.add_child(b)
	note = UI.label("Click a key, then press the new one." if waiting == "" else "Press the new key (Esc: leave it)", 14, UI.SOFT)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var last := HBoxContainer.new()
	last.add_child(note)
	body.add_child(last)
	var std := UI.button("Everything as it was", UI.GREY.lightened(0.4), Vector2(210, 36), 14)
	std.pressed.connect(func() -> void:
		Prefs.standard()
		waiting = ""
		_fill())
	last.add_child(std)


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if waiting == "" or k == null or not k.pressed or k.echo:
		return
	get_viewport().set_input_as_handled()
	var what := waiting
	waiting = ""
	var why := "" if k.physical_keycode == KEY_ESCAPE else Prefs.bind(what, k.physical_keycode)
	_fill()
	if why != "":
		note.text = why
		note.add_theme_color_override("font_color", UI.ORANGE)


# ------------------------------------------------------------------ saved games
func _saves() -> void:
	body.add_child(UI.caption("Earlier versions of your game  ·  АРХИВ", UI.GOLD))
	body.add_child(UI.wrap_label("The game saves itself all the time. Every quarter of an hour it also keeps a copy, so that nothing can be lost. You can go back to one of them; the present game is kept as a copy too.", 14, UI.SOFT, 520))
	var l := Game.earlier_games()
	if l.is_empty():
		body.add_child(UI.label("No copies yet: the first one comes with the next quarter of an hour.", 15, UI.TEXT))
	for e: Dictionary in l:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		body.add_child(row)
		var t := UI.label(SafeFile.span(Time.get_unix_time_from_system() - float(e["time"])), 16, UI.TEXT)
		t.custom_minimum_size = Vector2(150, 0)
		row.add_child(t)
		var w := UI.label("%d freed, %d creatures, %d coins" % [int(e["freed"]), int(e["crew"]), int(e["coins"])], 14, UI.SOFT)
		w.custom_minimum_size = Vector2(230, 0)
		row.add_child(w)
		var b := UI.button("Go back", UI.CYAN, Vector2(110, 34), 14)
		b.pressed.connect(func() -> void:
			if not b.has_meta("sure"):
				b.set_meta("sure", true)
				b.text = "Really?"
				UI.set_button_color(b, UI.RED)
				return
			Game.go_back_to(str(e["path"]))
			if main != null:
				main.toggle_exit_menu()
				main.show_map())
		row.add_child(b)


# ------------------------------------------------------------------ help
func _help() -> void:
	body.add_child(UI.caption("Something does not work?  ·  ПОМОЩЬ", UI.GOLD))
	body.add_child(UI.wrap_label("The button copies what the game wrote down about itself (your computer's graphics chip, the last errors; no names, no saved game) and opens the page for reports in your browser. Paste it there with %s and write in a sentence what you were doing." % ("Cmd+V" if UI.mac else "Ctrl+V"), 15, UI.SOFT, 520))
	var b := UI.button("Report a problem", UI.GOLD, Vector2(220, 42), 16)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(report())
		OS.shell_open(ISSUES)
		b.text = "Copied - now paste it")
	body.add_child(b)
	body.add_child(UI.label("Sunward %s" % str(ProjectSettings.get_setting("application/config/version", "")), 14, UI.SOFT))


## What helps to find a mistake: version, system, graphics chip, the last lines of the log
static func report() -> String:
	var out: Array = ["Sunward %s, %s, %s" % [str(ProjectSettings.get_setting("application/config/version", "")), OS.get_name(), OS.get_version()],
		"%s, %s" % [RenderingServer.get_video_adapter_name(), str(DisplayServer.screen_get_size())], ""]
	var home := OS.get_environment("USERPROFILE") if OS.has_environment("USERPROFILE") else OS.get_environment("HOME")
	var lines := FileAccess.get_file_as_string("user://logs/godot.log").split("\n", false)
	var from := maxi(0, lines.size() - 120)
	for i in range(from, lines.size()):
		out.append(lines[i].replace(home, "~").replace(home.replace("\\", "/"), "~") if home != "" else lines[i])
	return "\n".join(out)
