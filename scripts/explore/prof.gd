class_name Prof
## A small frame profiler: the game's systems add the time their update took; when a frame takes
## much longer than normal (a stutter), the slowest parts of THAT frame are written to the log, so
## the causes of stutters can be found and fixed.

static var on := true
static var cur: Dictionary = {}       # this frame: name -> microseconds
static var prev: Dictionary = {}      # the frame before
static var events: Array = []         # things that happened this frame (loading, building, ...)
static var prev_events: Array = []
static var last_us := 0
static var hitches := 0
static var frames := 0
static var hist: Dictionary = {}      # frame-time buckets over the run


static func add(name: String, t0: int) -> void:
	if not on:
		return
	cur[name] = int(cur.get(name, 0)) + Time.get_ticks_usec() - t0


static var page_last := 0
static var page_name := ""
static var page_t0 := 0
static var page_lines := 0


## (Dec 25) On the pages of the ship too: every picture that took long, for the log (main.gd, once per picture)
static func page(what: String) -> void:
	var now := Time.get_ticks_usec()
	if what != page_name:
		page_name = what
		page_t0 = now
	var ms := (now - page_last) / 1000.0
	if page_last > 0 and ms > 90.0 and page_lines < 400 and what != "ExploreScreen":
		page_lines += 1
		# (Dec 27: with what was going on, so that the reason can be found)
		print("SLOW %s: %.0f ms, %.1f s after it opened · scripts %.0f, drawing %.0f · %s" % [what, ms, (now - page_t0) / 1e6,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, RenderingServer.get_frame_setup_time_cpu(), ", ".join(page_events + was_events) if not (page_events.is_empty() and was_events.is_empty()) else "nothing special"])
	page_last = now
	was_events = page_events
	page_events = events.duplicate() if what != "ExploreScreen" else []
	if what != "ExploreScreen":
		events = []


static var page_events: Array = []
static var was_events: Array = []


## A piece of work in a menu that took a while (from t0, µs)
static func took(what: String, t0: int) -> void:
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if ms > 8.0:
		note("%s %.0f ms" % [what, ms])


## something unusual happened this frame (shown with a stutter if one follows)
static func note(what: String) -> void:
	if on and events.size() < 12:
		events.append(what)


## call once per frame (the explore screen does it): checks the last frame's length
static func frame() -> void:
	var now := Time.get_ticks_usec()
	if last_us == 0:
		last_us = now
		return
	var ms := (now - last_us) / 1000.0
	last_us = now
	frames += 1
	var b := "<20" if ms < 20.0 else ("<34" if ms < 34.0 else ("<50" if ms < 50.0 else ("<100" if ms < 100.0 else ">=100")))
	hist[b] = int(hist.get(b, 0)) + 1
	if ms > 60.0:
		hitches += 1
		var parts: Array = []
		var total := 0
		for k: String in cur:
			parts.append([int(cur[k]), k])
			total += int(cur[k])
		parts.sort_custom(func(a: Array, c: Array) -> bool: return a[0] > c[0])
		var s := ""
		for i in mini(parts.size(), 6):
			s += " %s=%.1f" % [parts[i][1], parts[i][0] / 1000.0]
		print("HITCH %.0f ms (scripts %.1f ms):%s%s" % [ms, total / 1000.0, s,
			("  events: " + ", ".join(events)) if not events.is_empty() else ""])
	if ms > 23.0 and ms <= 200.0 and Engine.max_fps != 30:
		# (Dec 27) a picture that came too late for its turn: what is longer in those than in the others?
		late += 1
		for k3: String in cur:
			late_sums[k3] = int(late_sums.get(k3, 0)) + int(cur[k3])
		late_cpu += RenderingServer.viewport_get_measured_render_time_cpu(late_vp) if late_vp.is_valid() else 0.0
		late_gpu += RenderingServer.viewport_get_measured_render_time_gpu(late_vp) if late_vp.is_valid() else 0.0
		for e: Variant in events:
			if late_events.size() < 5:
				late_events.append(str(e))
	for k2: String in cur:
		sums[k2] = int(sums.get(k2, 0)) + int(cur[k2])
	sum_frames += 1
	prev = cur
	prev_events = events
	cur = {}
	events = []


static var late := 0
static var late_sums := {}
static var late_cpu := 0.0
static var late_gpu := 0.0
static var late_events: Array = []
static var late_vp := RID()


## The pictures that came too late since the last call
static func lateness() -> String:
	if late == 0:
		return ""
	var parts: Array = []
	var total := 0
	for k: String in late_sums:
		parts.append([int(late_sums[k]), k])
		total += int(late_sums[k])
	parts.sort_custom(func(a: Array, c: Array) -> bool: return a[0] > c[0])
	var s := " · late %d (scripts %.1f:" % [late, total / 1000.0 / late]
	for i in mini(parts.size(), 3):
		s += " %s=%.1f" % [parts[i][1], parts[i][0] / 1000.0 / late]
	s += ", cpu %.1f, gpu %.1f%s)" % [late_cpu / late, late_gpu / late, "" if late_events.is_empty() else ", " + ", ".join(late_events)]
	late = 0
	late_sums = {}
	late_cpu = 0.0
	late_gpu = 0.0
	late_events = []
	return s


static var sums: Dictionary = {}     # name -> microseconds since the last averages()
static var sum_frames := 0


## The average time per frame of each system since the last call (and resets): "total 9.1 ms:
## wildlife=3.2 terrain_lod=2.0 ..."
static func averages() -> String:
	var parts: Array = []
	var total := 0
	for k: String in sums:
		parts.append([int(sums[k]), k])
		total += int(sums[k])
	parts.sort_custom(func(a: Array, c: Array) -> bool: return a[0] > c[0])
	var n := maxi(sum_frames, 1)
	var s := "scripts %.1f ms:" % (total / 1000.0 / n)
	for i in mini(parts.size(), 7):
		s += " %s=%.1f" % [parts[i][1], parts[i][0] / 1000.0 / n]
	sums = {}
	sum_frames = 0
	return s


static func summary() -> String:
	return "frames %d, stutters (>60 ms) %d, frame times %s" % [frames, hitches, str(hist)]


static func reset() -> void:
	hitches = 0
	frames = 0
	hist = {}
