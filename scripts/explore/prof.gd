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
	for k2: String in cur:
		sums[k2] = int(sums.get(k2, 0)) + int(cur[k2])
	sum_frames += 1
	prev = cur
	prev_events = events
	cur = {}
	events = []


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
