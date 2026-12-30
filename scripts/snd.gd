class_name Snd
## (Dec 25) Everything you hear that does not belong to a place: the music, the clicks and stamps of
## the interface, short fanfares. The volumes are kept in user://settings.json (Esc menu).
## The music and the sounds of the machines are made by our own synthesiser; steps, water, weather,
## impacts and animal voices are made from recordings in the public domain (see CREDITS.txt).

const SETTINGS := "user://settings.json"
const FADE := 2.6
const LOOPS := ["orbit", "hall", "lab", "battle", "boss", "danger"]      # (a planet's own piece plays once, then you hear the planet)

static var _root: Node = null
static var _pool := {}                    # recording -> AudioStreamPlayer
static var _now: AudioStreamPlayer = null
static var _track := ""
static var vol := {"music": 0.7, "sfx": 0.9, "ambient": 0.9}
static var _ready_done := false


## The sound channels (made once, before anything plays)
static func setup() -> void:
	if _ready_done:
		return
	_ready_done = true
	for b: String in ["Music", "Ambient", "World"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for b2: String in ["Ambient", "World"]:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		lp.resonance = 0.4
		AudioServer.add_bus_effect(AudioServer.get_bus_index(b2), lp)
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(b2), 0, false)
	_echo = AudioEffectReverb.new()
	_echo.dry = 1.0
	_echo.wet = 0.0
	_echo.hipass = 0.12
	_echo.predelay_msec = 40.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("World"), _echo)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("World"), 1, false)
	# (many loud things at once never crackle)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.4
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), lim)
	var f := FileAccess.open(SETTINGS, FileAccess.READ) if FileAccess.file_exists(SETTINGS) else null
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			for k: String in vol:
				vol[k] = clampf(float((d as Dictionary).get(k, vol[k])), 0.0, 1.0)
	_apply()


static func _apply() -> void:
	for e: Array in [["Music", "music"], ["Ambient", "ambient"], ["Master", "sfx"]]:
		var i := AudioServer.get_bus_index(str(e[0]))
		var v := float(vol[e[1]])
		# (the interface and the animals play on the master channel: the other two are measured against it)
		if e[0] != "Master":
			v = v / maxf(float(vol["sfx"]), 0.05)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.005)


static func set_volume(kind: String, v: float) -> void:
	vol[kind] = clampf(v, 0.0, 1.0)
	_apply()
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(vol))


static func _tree() -> Node:
	if _root == null or not is_instance_valid(_root):
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null:
			return null
		setup()
		_root = Node.new()
		_root.name = "Sound"
		_root.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_root)
	return _root


## Everything outside sounds dull: under water, behind the glass of the cockpit, without air
static var _echo: AudioEffectReverb = null
static func muffle(hz: float) -> void:
	for b: String in ["Ambient", "World"]:
		var i := AudioServer.get_bus_index(b)
		if i < 0 or AudioServer.get_bus_effect_count(i) < 1:
			continue
		var on := hz < 18000.0
		if AudioServer.is_bus_effect_enabled(i, 0) != on:
			AudioServer.set_bus_effect_enabled(i, 0, on)
		if on:
			(AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter).cutoff_hz = hz


## The echo of a place: [how big, how much its walls swallow, how loud]
static func room(r: Array) -> void:
	if _echo == null:
		return
	_echo.room_size = float(r[0])
	_echo.damping = float(r[1])
	_echo.wet = float(r[2])
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("World"), 1, float(r[2]) > 0.005)


## All recordings of a sound: "thud" -> thud0, thud1, thud2 ... (or the single one)
static var _takes := {}
static func takes(sound: String) -> Array:
	if _takes.has(sound):
		return _takes[sound]
	var out: Array = []
	for i in 8:
		var q := "res://audio/sfx/%s%d.wav" % [sound, i]
		if not ResourceLoader.exists(q):
			break
		out.append(ResourceLoader.load_threaded_get(q) if _asked.has(q) else load(q))
		_asked.erase(q)
	if out.is_empty():
		var p := path(sound)
		if p != "":
			out.append(load(p))
	_takes[sound] = out
	return out


## A sound that goes on without an end (wind, an engine, the air of a planet)
static func loop(sound: String) -> AudioStream:
	for p: String in ["res://audio/ambient/%s.ogg", "res://audio/sfx/%s.wav", "res://audio/ambient/%s.wav"]:
		if not ResourceLoader.exists(p % sound):
			continue
		var s: AudioStream = load(p % sound)
		var o := s as AudioStreamOggVorbis
		if o != null:
			o.loop = true
		var v := s as AudioStreamWAV
		if v != null:
			v.loop_mode = AudioStreamWAV.LOOP_FORWARD
			v.loop_begin = 0
			v.loop_end = int(v.get_length() * v.mix_rate)
		return s
	return null


## Loads the sounds of a planet in the background (while it is being built)
static func prepare(names: Array) -> void:
	for n: String in names:
		for i in 8:
			var q := "res://audio/sfx/%s%d.wav" % [n, i]
			if not ResourceLoader.exists(q):
				break
			if not ResourceLoader.has_cached(q):
				if ResourceLoader.load_threaded_request(q) == OK:
					_asked[q] = true


static var _asked := {}
## (one a picture: what was read in the background is ready for its first use)
static func fetch_one() -> void:
	for q: String in _asked:
		if ResourceLoader.load_threaded_get_status(q) == ResourceLoader.THREAD_LOAD_LOADED:
			takes(q.get_file().get_basename().rstrip("0123456789"))
			return


static func path(sound: String) -> String:
	for p: String in ["res://audio/sfx/%s.ogg", "res://audio/sfx/%s.wav", "res://audio/ambient/%s.wav"]:
		if ResourceLoader.exists(p % sound):
			return p % sound
	return ""


## A sound of the interface
static func ui(sound: String, volume := 1.0, pitch := 1.0) -> void:
	if Game.autotest:
		return
	var r := _tree()
	if r == null:
		return
	var all := takes(sound)
	if all.is_empty():
		return
	var st: AudioStream = all[randi() % all.size()]
	var key := st.resource_path
	if not _pool.has(key) or not is_instance_valid(_pool[key]):
		var a := AudioStreamPlayer.new()
		a.stream = st
		a.max_polyphony = 4
		r.add_child(a)
		_pool[key] = a
	var pl: AudioStreamPlayer = _pool[key]
	pl.volume_db = linear_to_db(clampf(volume, 0.01, 1.5))
	pl.pitch_scale = pitch
	if pl.is_inside_tree():
		pl.play()
	else:
		pl.play.call_deferred()


# ------------------------------------------------------------------ music
static var hold := false            # (a film with its own music runs: remember the piece, play it later)
static var _later := ""

static func resume() -> void:
	if _later != "":
		var tr := _later
		_later = ""
		music(tr)


## Fades over to another piece ("" = silence). The same piece just plays on.
static func music(track: String, fade := FADE, loud := 1.0) -> void:
	if hold and track != "":
		_later = track
		return
	if Game.autotest or track == _track:
		return
	var r := _tree()
	if r == null:
		return
	_track = track
	var old := _now
	_now = null
	if old != null and is_instance_valid(old):
		var tw := old.create_tween() if old.is_inside_tree() else null
		if tw != null:
			tw.tween_property(old, "volume_db", -50.0, fade).set_ease(Tween.EASE_IN)
			tw.tween_callback(old.queue_free)
		else:
			old.queue_free()
	var p := "res://audio/music/%s.ogg" % track
	if track == "" or not ResourceLoader.exists(p):
		return
	var a := AudioStreamPlayer.new()
	a.stream = load(p)
	if a.stream is AudioStreamOggVorbis:
		(a.stream as AudioStreamOggVorbis).loop = track in LOOPS
	a.bus = "Music"
	a.volume_db = -40.0
	a.autoplay = true
	r.add_child(a)
	a.finished.connect(func() -> void:
		if _now == a:
			_now = null
			_track = "")
	_now = a
	var go := func() -> void:
		if is_instance_valid(a) and a.is_inside_tree():
			a.create_tween().tween_property(a, "volume_db", linear_to_db(loud), fade * 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	go.call_deferred()


## A short fanfare over everything else (a battle won, a new creature)
static func sting(name: String, loud := 1.0) -> void:
	if Game.autotest:
		return
	var r := _tree()
	var p := "res://audio/music/%s.ogg" % name
	if r == null or not ResourceLoader.exists(p):
		return
	var a := AudioStreamPlayer.new()
	a.stream = load(p)
	a.bus = "Music"
	a.volume_db = linear_to_db(loud)
	a.autoplay = true
	a.finished.connect(a.queue_free)
	r.add_child(a)
	duck(0.06, maxf(2.0, a.stream.get_length() - 4.0))


static func playing() -> String:
	return _track


## Pull the music down for a moment (a big sound, the visor cracking)
static func duck(to := 0.35, time := 1.2) -> void:
	if _now == null or not is_instance_valid(_now) or not _now.is_inside_tree():
		return
	var tw := _now.create_tween()
	tw.tween_property(_now, "volume_db", linear_to_db(to), 0.15)
	tw.tween_interval(time)
	tw.tween_property(_now, "volume_db", 0.0, 1.0)
