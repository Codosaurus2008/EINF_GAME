class_name Prologue
extends CanvasLayer
## (Dec 25) The prologue and the epilogue: cut-out films in the inks of an old space poster
## (art/film/prologue.ogv, epilogue.ogv, drawn by a script). A new player sees the first one once,
## everyone else on the first page when they like; the other one when the Sun is free.
## The page that comes after it is set up behind the black before the film starts.

var vid: VideoStreamPlayer
var black: ColorRect
var hint: Label
var done := false


static func there(film := "prologue") -> bool:
	return ResourceLoader.exists("res://art/film/%s.ogv" % film) and not Game.autotest


## `behind` builds the page that is seen afterwards (may be an empty Callable)
static func play(main: Node, behind := Callable(), film := "prologue") -> void:
	if not there(film):
		if behind.is_valid():
			behind.call()
		return
	var p := Prologue.new()
	main.add_child(p)
	p._run(main, behind, film)


func _init() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS


func _run(main: Node, behind: Callable, film: String) -> void:
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(black)
	Snd.hold = true
	Snd.music("", 0.5)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var tw := create_tween()
	tw.tween_property(black, "color:a", 1.0, 0.35)
	await tw.finished
	if behind.is_valid():
		behind.call()
	var good := 0
	var t0 := Time.get_ticks_msec()
	while good < 3 and Time.get_ticks_msec() - t0 < 3000:
		var a := Time.get_ticks_msec()
		await get_tree().process_frame
		good = good + 1 if Time.get_ticks_msec() - a < 60 else 0
	var page: Control = main.get("screen")
	if is_instance_valid(page):
		page.visible = false
		page.process_mode = Node.PROCESS_MODE_DISABLED
	vid = VideoStreamPlayer.new()
	vid.stream = load("res://art/film/%s.ogv" % film)
	vid.expand = true
	vid.bus = "Music"
	vid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vid)
	_fit()
	get_viewport().size_changed.connect(_fit)
	vid.play()
	hint = UI.label("Space - skip", 13, Color(1, 1, 1, 0.55))
	hint.position = Vector2(1170, 690)
	add_child(hint)
	hint.create_tween().tween_property(hint, "modulate:a", 0.0, 1.2).set_delay(4.0)
	while not done and vid.is_playing():
		await get_tree().process_frame
	if is_instance_valid(page):
		page.visible = true
		page.process_mode = Node.PROCESS_MODE_PAUSABLE
	var a2 := create_tween()
	a2.tween_property(vid, "modulate:a", 0.0, 0.25)
	a2.parallel().tween_property(vid, "volume_db", -40.0, 0.25)
	await a2.finished
	vid.stop()
	Snd.hold = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Snd.resume()
	var a3 := create_tween()
	a3.tween_property(black, "color:a", 0.0, 0.7)
	await a3.finished
	queue_free()


func _exit_tree() -> void:
	Snd.hold = false
	if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## 16:9 in the middle of whatever screen this is
func _fit() -> void:
	if vid == null:
		return
	var s := black.get_viewport_rect().size
	var k := minf(s.x / 16.0, s.y / 9.0)
	vid.size = Vector2(16, 9) * k
	vid.position = (s - vid.size) * 0.5


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	var m := event as InputEventMouseButton
	if vid != null and ((k and k.pressed and not k.echo and k.physical_keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER]) or (m and m.pressed)):
		done = true
	get_viewport().set_input_as_handled()
