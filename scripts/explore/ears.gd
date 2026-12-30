class_name Ears
extends Node3D
## (Dec 25) What you hear on a planet. Every sound has several recordings, several can ring at the same
## time, and what happens somewhere is heard from there. The air of the planet lies underneath (by day
## and by night), the sea, a stream or the lava close by are heard louder the nearer you are, and now
## and then an animal calls. Under water, inside the capsule and on Pebble (no air: only what the suit
## carries) everything is muffled; caves of ice and fungus echo.

const DRY := ["chirp", "click", "beep", "beep_go", "scan", "scan_done", "orb_catch", "orb_home", "visorcrack", "hurt", "place"]      # (in your helmet, not out there)
const CABIN := ["clank", "door", "door_shut", "thud", "horn", "squeak", "groan", "touchdown", "crash", "impact"]      # (with you inside the capsule: not muffled)
const ECHO := {"glacia": [0.85, 0.35, 0.16], "mycelia": [0.75, 0.55, 0.18], "ferrum": [0.55, 0.6, 0.09], "voltara": [0.65, 0.5, 0.10], "verdis": [0.40, 0.8, 0.05], "aquora": [0.35, 0.7, 0.04], "solara": [0.45, 0.6, 0.06], "pebble": [0.1, 1.0, 0.0]}
const FLAT := 14
const ROUND := 16

var es: ExploreScreen
var w: SphereWorld
var flat: Array[AudioStreamPlayer] = []
var around: Array[AudioStreamPlayer3D] = []
var _last := {}                       # sound -> which of its recordings came last
var day: AudioStreamPlayer = null
var night: AudioStreamPlayer = null
var sea: AudioStreamPlayer = null     # waves, a stream or lava close by
var under: AudioStreamPlayer = null
var sea_k := 0.0
var _look := 0.0
var _call := 6.0
var _far := 20.0
var _cut := 20000.0
var _ride := 0.0


func setup(s: ExploreScreen) -> void:
	es = s
	w = s.world
	name = "Ears"
	Snd.setup()
	Snd.room(ECHO.get(w.pid, [0.4, 0.6, 0.05]))
	for i in FLAT:
		var a := AudioStreamPlayer.new()
		add_child(a)
		flat.append(a)
	for i in ROUND:
		var b := AudioStreamPlayer3D.new()
		b.bus = "World"
		b.max_distance = 90.0
		b.panning_strength = 0.9
		b.attenuation_filter_cutoff_hz = 4200.0
		b.attenuation_filter_db = -18.0
		add_child(b)
		around.append(b)
	var bed := str(w.biome["sound"])
	day = _bed(bed)
	night = _bed(bed + "_night")
	var liquid := str(w.biome.get("water", ""))
	if w.pid != "pebble":
		sea = _bed("lavahiss" if liquid == "lava" or w.terrain.river_liquid == "lava" else ("waves" if liquid == "ocean" else "stream"))
	under = _bed("under")
	_call = randf_range(5.0, 9.0)


func _bed(f: String) -> AudioStreamPlayer:
	var st := Snd.loop(f)
	if st == null:
		return null
	var a := AudioStreamPlayer.new()
	a.stream = st
	a.bus = "Ambient"
	a.volume_db = -60.0
	add_child(a)
	return a


## A sound: `at` = where it comes from (null: right here); near: up to there it is at full strength
## (0: the volume already counts the distance, only the direction is heard)
func play(sound: String, volume := 1.0, at: Variant = null, near := 7.0, pitch := 1.0) -> void:
	var all := Snd.takes(sound)
	if all.is_empty():
		return
	var k := randi() % all.size()
	if all.size() > 1 and k == int(_last.get(sound, -1)):
		k = (k + 1) % all.size()
	_last[sound] = k
	var st: AudioStream = all[k]
	var vary := 0.10 if all.size() == 1 else 0.06
	pitch *= randf_range(1.0 - vary, 1.0 + vary)
	var db := linear_to_db(clampf(volume, 0.02, 1.4))
	if typeof(at) == TYPE_VECTOR3 and not sound in DRY:
		var b := _free3()
		b.stream = st
		b.volume_db = db
		b.pitch_scale = pitch
		b.global_position = at
		b.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED if near <= 0.0 else AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		b.unit_size = maxf(near, 1.0)
		b.play()
		return
	var a := _free()
	a.stream = st
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = "Master" if sound in DRY or es.mode != "foot" and sound in CABIN else "World"
	a.play()


func _free() -> AudioStreamPlayer:
	var best := flat[0]
	var most := -1.0
	for a in flat:
		if not a.playing:
			return a
		var p := a.get_playback_position() - a.volume_db * 0.05
		if p > most:
			most = p
			best = a
	return best


func _free3() -> AudioStreamPlayer3D:
	var best := around[0]
	var most := -1.0
	for a in around:
		if not a.playing:
			return a
		var p := a.get_playback_position()
		if p > most:
			most = p
			best = a
	return best


func _level(a: AudioStreamPlayer, k: float, delta: float, speed := 1.6) -> void:
	if a == null:
		return
	if k > 0.01 and not a.playing:
		a.play(randf() * maxf(a.stream.get_length() - 1.0, 0.0))
	a.volume_db = lerpf(a.volume_db, linear_to_db(maxf(k, 0.0008)), minf(1.0, delta * speed))
	if k <= 0.01 and a.playing and a.volume_db < -48.0:
		a.stop()


func _process(delta: float) -> void:
	if es == null or not es.ready_done or es.loader != null or es.tour:
		return
	Snd.fetch_one()
	var deep := es.mode == "foot" and es.explorer != null and w.underwater > 0.0
	var cabin := es.mode != "foot"
	# --- how it is muffled
	var want := 20000.0
	if deep:
		want = 520.0
	elif cabin:
		want = 1500.0 if w.pid != "pebble" else 500.0
	elif w.pid == "pebble":
		want = 1100.0
	_cut = exp(lerpf(log(_cut), log(want), minf(1.0, delta * 5.0)))
	Snd.muffle(_cut)
	# --- the air of the planet
	var dk := w.daylight if night != null else 1.0
	var calm := 1.0 - 0.6 * clampf(float(w.weather.amounts.get("rain", 0.0)), 0.0, 1.0) - 0.35 * es.storm_k()
	calm = maxf(calm, 0.15) * (0.45 if cabin else 1.0) * (0.12 if deep else 1.0)
	_level(day, dk * calm, delta)
	_level(night, (1.0 - dk) * calm, delta)
	_level(under, 0.9 if deep else 0.0, delta, 5.0)
	# --- water or lava close by
	_look -= delta
	if _look <= 0.0:
		_look = 0.45
		sea_k = _shore() if sea != null else 0.0
	_level(sea, sea_k * (0.4 if cabin else 1.0) * (0.25 if deep else 1.0), delta, 2.0)
	if cabin or deep:
		return
	_animals(delta)
	_hooves(delta)


## 0..1: how close the sea, a stream or the lava is
func _shore() -> float:
	var p := w.player_pos()
	if p.length() < 1.0:
		return 0.0
	var u := p.normalized()
	var alt := p.length() - w.radius
	var t1 := u.cross(Vector3(0.31, 0.87, 0.38)).normalized()
	var t2 := u.cross(t1)
	var best := 0.0
	var rivers := not w.terrain.rivers.is_empty()
	var ocean := str(w.biome.get("water", "")) in ["ocean", "lava"]
	for ring: Array in [[0.0, 1.0], [4.0, 0.95], [9.0, 0.7], [17.0, 0.42], [28.0, 0.2]]:
		if float(ring[1]) <= best:
			break
		var n := 1 if ring[0] == 0.0 else 6
		for i in n:
			var an := TAU * (float(i) + float(ring[0]) * 0.13) / n
			var d := (u + (t1 * cos(an) + t2 * sin(an)) * float(ring[0]) / w.radius).normalized()
			if (rivers and w.terrain.river_surface(d) > -INF) or (ocean and w.terrain.height(d) < w.water_level - 0.05):
				best = float(ring[1])
				break
	return best * clampf(1.3 - maxf(alt - 6.0, 0.0) / 30.0, 0.0, 1.0)


## Now and then an animal near by calls: small ones chirp, big ones low
func _animals(delta: float) -> void:
	_call -= delta
	if _call > 0.0:
		return
	_call = randf_range(3.5, 9.0)
	if es.hz_state != "calm" or w.pid == "pebble":
		return
	var pp := w.player_pos()
	var near: Array = []
	for a: Variant in w.animals:
		var q := a as Wildlife
		if q == null or not is_instance_valid(q) or q.held or q.aquatic() or q.loc == "sessile" or q.mad != "":
			continue
		if q.position.distance_squared_to(pp) < 34.0 * 34.0:
			near.append(q)
	if near.is_empty():
		return
	call_of(near[randi() % near.size()], 0.8)


## The voice of an animal: its own pitch, always the same for a species
func call_of(q: Wildlife, vol := 1.0) -> void:
	var h := absi(hash(q.species_id))
	var kind := "call_s" if q.size < 0.55 or q.flies() else ("call_m" if q.size < 1.3 else "call_l")
	var takes := Snd.takes(kind)
	if takes.is_empty():
		return
	var b := _free3()
	b.stream = takes[h % takes.size()]
	b.volume_db = linear_to_db(vol)
	b.pitch_scale = lerpf(0.78, 1.25, float(h / 7 % 100) / 100.0) * randf_range(0.95, 1.05) * clampf(1.15 - q.size * 0.12, 0.7, 1.15)
	b.global_position = q.global_position
	b.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	b.unit_size = 6.0 + q.size * 4.0
	b.play()


## The steps of the animal you ride
func _hooves(delta: float) -> void:
	var q := es.riding
	if q == null or not is_instance_valid(q) or q.flies() or es.ride_air or q.swim_k > 0.4:
		_ride = 0.1
		return
	var v := es.ride_vel.length()
	if v < 0.5:
		_ride = 0.05
		return
	_ride -= delta * v
	if _ride <= 0.0:
		_ride = clampf(0.55 + q.size * 0.55, 0.6, 1.9) * randf_range(0.85, 1.15)
		play("hoof", clampf(0.16 + q.size * 0.16, 0.18, 0.5) * (1.25 if v > 5.0 else 1.0), null, 7.0, clampf(1.35 - q.size * 0.22, 0.75, 1.35))


func _exit_tree() -> void:
	Snd.muffle(20000.0)
	Snd.room([0.0, 1.0, 0.0])
