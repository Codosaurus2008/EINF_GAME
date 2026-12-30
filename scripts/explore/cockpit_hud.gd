class_name CockpitHud
extends Control
## The three screens of the cockpit in one picture: the main screen (0-800), the scanner (800-1220)
## and the planet screen (1220-1640). Everything on them is real: height, speed, hull, weather, the
## animals around the capsule, how far the planet is loaded. Redrawn ten times a second.

# (Dec 24: green phosphor, amber lamps - the tubes of the eighties; the right one is a small TV)
const BG := Color("#0a0f09")
const CY := Color("#9cc790")
const DIM := Color("#4c6147")
const AM := Color("#e8b155")
const GR := Color("#b2de98")
const RD := Color("#ea6549")
const TX := Color("#e4eed4")
var clock := 0.0
var t := 0.0
var d := {"phase": "ground"}       # what to show, see the _draw functions
var globe: Control = null
var globe_id := ""
var hf: Font
var bf: Font


func _ready() -> void:
	hf = UI.mono_font()
	bf = UI.mono_font()


## The planet on the right screen
func show_planet(id: String) -> void:
	if id == globe_id:
		return
	globe_id = id
	if globe != null:
		globe.queue_free()
		globe = null
	if id == "" or id == "ship":
		return
	globe = Cosmos.globe(id, 98.0, Vector3(-0.6, -0.45, 0.55))
	globe.position = Vector2(1430, 176)
	add_child(globe)


func _s(p: Vector2, s: String, size := 20, col := TX, f: Font = null) -> void:
	draw_string(f if f else hf, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _c(p: Vector2, s: String, size := 20, col := TX, f: Font = null) -> void:
	draw_string(f if f else hf, p - Vector2(400, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 800, size, col)


func _r(p: Vector2, s: String, size := 20, col := TX, f: Font = null) -> void:
	draw_string(f if f else hf, p - Vector2(400, 0), s, HORIZONTAL_ALIGNMENT_RIGHT, 400, size, col)


func _v(k: String, def: float) -> float:
	return float(d.get(k, def))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	_grid(Rect2(0, 0, 800, 516), 40)
	_main()
	draw_rect(Rect2(800, 0, 840, 516), BG)
	_grid(Rect2(800, 0, 420, 420), 35)
	_grid(Rect2(1220, 0, 420, 420), 35)
	draw_set_transform(Vector2(800, 0))
	if str(d["phase"]) == "space":
		_checklist()
	else:
		_radar()
	draw_set_transform(Vector2(1220, 0))
	_planet()
	draw_set_transform(Vector2.ZERO)


func _grid(r: Rect2, st: int) -> void:
	for x in range(int(r.position.x), int(r.end.x), st):
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(CY, 0.045), 1.0)
	for y in range(0, int(r.end.y), st):
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(CY, 0.045), 1.0)


# ------------------------------------------------------------------ main screen
func _main() -> void:
	var ph := str(d["phase"])
	draw_rect(Rect2(0, 0, 800, 44), Color(CY, 0.10))
	draw_line(Vector2(0, 44), Vector2(800, 44), Color(CY, 0.5), 2.0)
	var ti := {"space": "APPROACH", "descent": "LANDING", "ground": "SYSTEMS", "count": "LAUNCH", "ascent": "ASCENT"}
	_s(Vector2(20, 31), str(ti.get(ph, "SYSTEMS")), 24, CY, bf)
	_c(Vector2(400, 31), str(d.get("planet", "")).to_upper(), 24, TX, bf)
	_r(Vector2(780, 31), str(d.get("clock", "00:00")), 24, CY)
	match ph:
		"space": _approach()
		"descent", "ascent": _attitude(ph == "descent")
		"count": _count()
		_: _systems()
	var hz := str(d.get("hz", ""))
	if hz != "" and ph == "ground":
		_warning(hz)
	# message line
	draw_rect(Rect2(0, 470, 800, 46), Color(0.03, 0.045, 0.025, 0.92))
	draw_line(Vector2(0, 470), Vector2(800, 470), Color(CY, 0.35), 1.5)
	var ms := str(d.get("msg", ""))
	var line := ("> " + ms) if ms != "" else ("> _" if fmod(t, 1.0) < 0.5 else ">")
	var ls := 21
	while ls > 14 and hf.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x > 756.0:
		ls -= 1
	_s(Vector2(20, 501), line, ls, AM if d.get("msg_hot", false) else Color(TX, 0.8))


func _bar(p: Vector2, w: float, k: float, col: Color) -> void:
	draw_rect(Rect2(p, Vector2(w, 12)), Color(col, 0.16))
	var n := int(w / 9.0)
	for i in n:
		if float(i) / n < k:
			draw_rect(Rect2(p + Vector2(i * 9.0, 0), Vector2(7, 12)), col)


func _row(y: float, name_: String, val: String, col := TX, k := -1.0) -> void:
	_s(Vector2(404, y), name_, 18, Color(CY, 0.75))
	_r(Vector2(772, y), val, 22, col, bf)
	if k >= 0.0:
		_bar(Vector2(404, y + 9), 368, k, col)
	else:
		draw_line(Vector2(404, y + 13), Vector2(772, y + 13), Color(CY, 0.16), 1.0)


func _systems() -> void:
	var hull := _v("hull", 100.0)
	var hc := GR if hull > 70.0 else (AM if hull > 35.0 else RD)
	_capsule(Vector2(200, 262), 1.0, hc, hull < 99.0)
	_row(90, "HULL", "%d %%" % int(hull), hc, hull / 100.0)
	_row(146, "ANIMALS", "%d / %d" % [int(_v("cargo", 0)), int(_v("cargo_max", 6))], TX, _v("cargo", 0) / maxf(_v("cargo_max", 6), 1.0))
	var open := bool(d.get("door", false))
	_row(202, "DOOR", "OPEN" if open else "LOCKED", AM if open else GR)
	_row(248, "OUTSIDE", str(d.get("weather", "-")))
	_row(294, "TEMPERATURE", str(d.get("temp", "-")))
	_row(340, "GRAVITY", "%.1f m/s2" % _v("gravity", 9.8))
	_row(386, "TIME OF DAY", str(d.get("day", "-")))
	var ok := hull > 99.0 and not open
	_c(Vector2(588, 444), "READY TO FLY" if ok else ("REPAIR NEEDED" if hull < 99.0 else "CLOSE THE DOOR"), 24, GR if ok else AM, bf)


## Side view of the capsule in lines
func _capsule(c: Vector2, k: float, col: Color, hurt: bool) -> void:
	var o := PackedVector2Array()
	for i in 49:
		var a := TAU * i / 48.0
		var e := 1.0 / pow(pow(absf(cos(a)), 2.4) + pow(absf(sin(a)), 2.4), 1.0 / 2.4)
		o.append(c + Vector2(cos(a) * 128.0, sin(a) * 82.0) * e * k)
	draw_colored_polygon(o, Color(col, 0.10))
	draw_polyline(o, col, 3.0, true)
	draw_arc(c + Vector2(70, -26) * k, 40 * k, -1.9, 1.0, 20, CY, 3.0, true)
	draw_rect(Rect2(c + Vector2(-34, -44) * k, Vector2(54, 92) * k), Color(CY, 0.8), false, 2.5)
	draw_circle(c + Vector2(-7, -14) * k, 13 * k, Color(CY, 0.8), false, 2.5, true)
	for x: float in [-70.0, 60.0]:
		draw_polyline(PackedVector2Array([c + Vector2(x, 78) * k, c + Vector2(x * 1.25, 122) * k, c + Vector2(x * 1.25 - 18, 124) * k, c + Vector2(x * 1.25 + 18, 124) * k]), Color(col, 0.9), 3.0, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-126, -30) * k, c + Vector2(-172, -44) * k, c + Vector2(-172, 40) * k, c + Vector2(-126, 26) * k]), Color(col, 0.28))
	draw_line(c + Vector2(-40, -82) * k, c + Vector2(-62, -138) * k, Color(col, 0.8), 2.5, true)
	if fmod(t, 1.2) < 0.6:
		draw_circle(c + Vector2(-62, -138) * k, 5 * k, RD, true, -1, true)
	if hurt and fmod(t, 0.8) < 0.5:
		for p: Vector2 in [Vector2(-60, -30), Vector2(40, 36), Vector2(-86, 30)]:
			var q := c + p * k
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -16), q + Vector2(15, 11), q + Vector2(-15, 11)]), RD)
			_c(q + Vector2(0, 9), "!", 18, BG, bf)
	draw_line(c + Vector2(-190, 126) * k, c + Vector2(190, 126) * k, Color(CY, 0.35), 2.0)


func _warning(hz: String) -> void:
	var on := str(d.get("hz_state", "warn")) == "active"
	var bl := 0.65 + 0.35 * sin(t * 7.0)
	draw_rect(Rect2(20, 62, 760, 392), Color(0.13, 0.035, 0.02, 0.95))
	draw_rect(Rect2(20, 62, 760, 392), Color(RD, bl), false, 5.0)
	var c := Vector2(150, 220)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -92), c + Vector2(90, 66), c + Vector2(-90, 66)]), Color(AM, bl))
	_c(c + Vector2(0, 46), "!", 118, Color("#2a0a02"), bf)
	draw_string(bf, Vector2(270, 170), hz.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 500, 52 if hz.length() < 15 else 40, TX)
	_s(Vector2(272, 220), "IT IS HERE" if on else "ARRIVES IN", 26, AM)
	_s(Vector2(270, 306), "%02d s" % maxi(0, ceili(_v("hz_left", 0.0))), 84, TX if not on else AM, bf)
	_c(Vector2(400, 412), "YOU ARE SAFE IN THE CAPSULE" if on else "STAY INSIDE OR FIND SHELTER", 28, GR if on else AM, bf)


func _count() -> void:
	var n := _v("count", 3.0)
	var k := n - floorf(n)
	_c(Vector2(400, 330), str(ceili(n)) if n > 0.0 else "GO", 230, AM if n > 0.0 else GR, bf)
	draw_arc(Vector2(400, 256), 170, -PI * 0.5, -PI * 0.5 + TAU * k, 80, Color(AM, 0.9), 12.0, true)
	draw_arc(Vector2(400, 256), 170, 0, TAU, 80, Color(AM, 0.16), 12.0, true)
	var st := ["DOOR", "PUMPS", "GUIDANCE", "ENGINE"]
	for i in 4:
		var ok := n < 3.0 - i * 0.7
		_s(Vector2(36, 110 + i * 44), st[i], 20, GR if ok else DIM)
		_r(Vector2(764, 110 + i * 44), "GO" if ok else "...", 22, GR if ok else DIM, bf)


## Artificial horizon with height and speed
func _attitude(down: bool) -> void:
	var r := Rect2(150, 60, 500, 396)
	var c := r.get_center()
	var pit := _v("pitch", 0.0)
	var rol := _v("roll", 0.0)
	var sky := Color("#8fb487")
	var gnd := Color("#4a4a2c")
	var up := Vector2(sin(rol), -cos(rol))
	var sd := Vector2(-up.y, up.x)
	var h := c - up * pit * 420.0
	var box := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for q: Array in [[1.0, sky.darkened(0.45)], [-1.0, gnd.darkened(0.45)]]:
		var u := up * float(q[0])
		var half := PackedVector2Array([h - sd * 900.0, h + sd * 900.0, h + sd * 900.0 + u * 1200.0, h - sd * 900.0 + u * 1200.0])
		for pl: PackedVector2Array in Geometry2D.intersect_polygons(half, box):
			draw_colored_polygon(pl, q[1])
	for i in range(-4, 5):
		var p := h + up * i * 73.0
		if not r.grow(-16).has_point(p):
			continue
		var w := 150.0 if i == 0 else (60.0 if i % 2 == 0 else 34.0)
		draw_line(p - sd * w, p + sd * w, Color(TX, 0.9 if i == 0 else 0.55), 3.0 if i == 0 else 2.0, true)
		if i != 0 and i % 2 == 0:
			_s(p + sd * (w + 8.0) + Vector2(0, 6), str(absi(i * 10)), 16, Color(TX, 0.7))
	draw_polyline(PackedVector2Array([c + Vector2(-92, 0), c + Vector2(-34, 0), c + Vector2(-18, 16), c + Vector2(0, 0), c + Vector2(18, 16), c + Vector2(34, 0), c + Vector2(92, 0)]), AM, 5.0, true)
	draw_rect(r, Color(CY, 0.6), false, 2.5)
	_tape(Rect2(16, 60, 122, 396), _v("speed", 0.0), "M/S", 5.0, false)
	_tape(Rect2(662, 60, 122, 396), _v("alt", 0.0), "KM" if _v("alt", 0.0) > 5000.0 else "M", 10.0, true)
	if down and _v("alt", 99.0) < 8.0 and fmod(t, 0.5) < 0.3:
		_c(Vector2(400, 110), "GROUND CONTACT", 30, AM, bf)
	elif not down:
		_c(Vector2(400, 110), "ENGINE  %d %%" % int(_v("thr", 0.0) * 100.0), 26, GR if _v("thr", 0.0) > 0.02 else CY, bf)


func _tape(r: Rect2, v: float, unit: String, st: float, right: bool) -> void:
	var show := v / 1000.0 if unit == "KM" else v
	if unit == "KM":
		st = 1.0
	draw_rect(r, Color(CY, 0.07))
	var cy := r.get_center().y
	var px := 34.0 / st
	var i0 := int(floorf((show - 200.0 / px) / st))
	for i in range(i0, i0 + 14):
		var y := cy - (i * st - show) * px
		if i < 0 or y < r.position.y + 14 or y > r.end.y - 14:
			continue
		var x := r.position.x if right else r.end.x
		var s := 1.0 if right else -1.0
		draw_line(Vector2(x, y), Vector2(x + s * (22.0 if i % 2 == 0 else 12.0), y), Color(CY, 0.8), 2.0)
		if i % 2 == 0:
			if right:
				_s(Vector2(x + 30, y + 7), str(int(i * st)), 18, Color(TX, 0.6))
			else:
				_r(Vector2(x - 30, y + 7), str(int(i * st)), 18, Color(TX, 0.6))
	draw_rect(Rect2(r.position.x, cy - 24, r.size.x, 48), BG)
	draw_rect(Rect2(r.position.x, cy - 24, r.size.x, 48), AM, false, 2.5)
	_c(Vector2(r.get_center().x, cy + 11), ("%.1f" % show) if unit == "KM" or show < 10.0 else str(int(show)), 32, TX, bf)
	_c(Vector2(r.get_center().x, r.end.y - 6), unit, 16, CY)


## On the way: the course to the planet
func _approach() -> void:
	var k := _v("progress", 0.0)
	var pc := Vector2(920, 330)
	var col := CY
	for i in 5:
		draw_arc(pc, 250.0 + i * 26.0, PI * 0.72, PI * 1.45, 60, Color(col, 0.34 - i * 0.06), 2.0, true)
	draw_circle(pc, 246, Color(DIM, 0.42), true, -1, true)
	draw_arc(pc, 246, 0, TAU, 96, Color(col, 0.9), 3.0, true)
	# the course: a curve in, the capsule on it
	var a := Vector2(40, 420)
	var b := Vector2(420, 60)
	var e := pc + Vector2.from_angle(PI * 1.06) * 247.0
	var pts := PackedVector2Array()
	for i in 41:
		var s := i / 40.0
		pts.append(a.lerp(b, s).lerp(b.lerp(e, s), s))
	for i in 40:
		var s2 := i / 40.0
		draw_line(pts[i], pts[i + 1] if s2 < k else pts[i].lerp(pts[i + 1], 0.45), GR if s2 < k else Color(CY, 0.55), 3.0, true)
	var at := pts[clampi(int(k * 40.0), 0, 40)]
	draw_circle(at, 9, AM, true, -1, true)
	draw_arc(at, 15 + 6 * sin(t * 5.0), 0, TAU, 30, Color(AM, 0.6), 2.5, true)
	draw_arc(e, 16, 0, TAU, 30, GR, 2.5, true)
	draw_line(e - Vector2(26, 0), e + Vector2(26, 0), GR, 2.0)
	draw_line(e - Vector2(0, 26), e + Vector2(0, 26), GR, 2.0)
	_s(Vector2(28, 92), "DISTANCE", 18, Color(CY, 0.8))
	_s(Vector2(26, 140), "%s km" % _thou(int(pow(1.0 - k, 1.6) * 38400.0)), 46, TX, bf)
	_s(Vector2(28, 186), "SPEED", 18, Color(CY, 0.8))
	_s(Vector2(26, 226), "%.1f km/s" % (1.2 + 9.4 * sin(clampf(k, 0.0, 1.0) * PI)), 34, TX, bf)
	draw_rect(Rect2(28, 436, 744, 18), Color(CY, 0.12))
	draw_rect(Rect2(28, 436, 744 * k, 18), GR)
	for i in 21:
		draw_line(Vector2(28 + 744 * i / 20.0, 430), Vector2(28 + 744 * i / 20.0, 436), Color(CY, 0.6), 1.5)
	_r(Vector2(772, 424), "%d %%" % int(k * 100.0), 26, GR, bf)


static func _thou(n: int) -> String:
	var s := str(n)
	return s if s.length() < 4 else s.substr(0, s.length() - 3) + " " + s.substr(s.length() - 3)


# ------------------------------------------------------------------ left screen
func _head(title: String, right := "") -> void:
	draw_rect(Rect2(0, 0, 420, 36), Color(CY, 0.10))
	_s(Vector2(14, 26), title, 20, CY, bf)
	if right != "":
		_r(Vector2(406, 26), right, 20, TX)


## The left tube is round: everything sits in a circle of 200 around (210, 210)
func _checklist() -> void:
	_c(Vector2(210, 60), "FLIGHT PLAN", 21, CY, bf)
	draw_line(Vector2(110, 70), Vector2(310, 70), Color(CY, 0.5), 1.5)
	var st: Array = d.get("steps", [])
	var k := _v("progress", 0.0)
	for i in st.size():
		var y := 103.0 + i * 33.0
		var at := (i + 1.0) / st.size()
		var done := k >= at - 0.001
		var now := not done and k >= float(i) / st.size()
		var c := GR if done else (AM if now else DIM)
		var x := 210.0 - sqrt(maxf(188.0 * 188.0 - (y - 214.0) * (y - 214.0), 0.0)) + 26.0
		x = maxf(x, 52.0)
		draw_rect(Rect2(x, y - 16, 20, 20), c, false, 2.0)
		if done:
			draw_polyline(PackedVector2Array([Vector2(x + 4, y - 7), Vector2(x + 9, y - 1), Vector2(x + 18, y - 14)]), GR, 3.4, true)
		elif now:
			draw_arc(Vector2(x + 10, y - 6), 5, t * 5.0, t * 5.0 + 4.2, 14, AM, 3.0, true)
		_s(Vector2(x + 32, y), str(st[i]), 19, TX if done or now else Color(DIM, 1.0))
	_c(Vector2(210, 380), str(d.get("nr", "")), 17, CY)


## What is around the capsule: the nose points up
func _radar() -> void:
	var c := Vector2(210, 210)
	var r := 190.0
	draw_circle(c, r, Color("#12210f"), true, -1, true)
	var sw := fmod(t * 1.9, TAU)
	for i in 26:
		var a := sw - i * 0.045
		draw_line(c, c + Vector2.from_angle(a) * r, Color(GR, 0.24 * (1.0 - i / 26.0)), 9.0)
	for i in 4:
		draw_arc(c, r * (i + 1) / 4.0, 0, TAU, 72, Color(GR, 0.30 if i < 3 else 0.8), 1.5 if i < 3 else 2.5, true)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(GR, 0.22), 1.5)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(GR, 0.22), 1.5)
	for i in 24:
		var a2 := TAU * i / 24.0 - _v("yaw", 0.0)
		draw_line(c + Vector2.from_angle(a2) * r, c + Vector2.from_angle(a2) * (r - (14.0 if i % 6 == 0 else 7.0)), GR, 2.0, true)
	for b: Array in d.get("blips", []):
		var p: Vector2 = c + (b[0] as Vector2) * (r - 8.0)
		var what := str(b[2])
		var col := RD if what == "warn" else (AM if what == "site" else TX)
		var age := fposmod(sw - (p - c).angle(), TAU) / TAU
		var al := 1.0 - age * 0.65
		match what:
			"site":
				draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 14)), Color(col, al), false, 3.0)
			"warn":
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -11), p + Vector2(10, 8), p + Vector2(-10, 8)]), Color(col, al))
			_:
				draw_circle(p, 5.5, Color(col, al), true, -1, true)
				draw_circle(p, 10.0, Color(col, al * 0.25), true, -1, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -13), c + Vector2(9, 10), c + Vector2(0, 5), c + Vector2(-9, 10)]), TX)
	_c(Vector2(210, 368), "%d ANIMALS" % int(_v("near", 0)), 18, GR)
	_c(Vector2(210, 62), "%d m" % int(_v("range", 60.0)), 17, Color(GR, 0.8))


# ------------------------------------------------------------------ right screen
func _planet() -> void:
	var ds := str(d.get("dest_name", ""))
	var ph := str(d["phase"])
	_head("DESTINATION" if ph in ["ground", "count", "ascent"] else "PLANET", str(d.get("dest_nr", "")))
	if globe == null:
		_ship(Vector2(210, 176))
	else:
		for i in 3:
			draw_arc(Vector2(210, 176), 118 + i * 9, t * (0.3 + i * 0.2) + i, t * (0.3 + i * 0.2) + i + 1.4, 30, Color(CY, 0.4), 2.0, true)
	_c(Vector2(210, 334), ds.to_upper(), 34, TX, bf)
	draw_string(UI.narrow_font(), Vector2(16, 364), str(d.get("dest_kind", "")), HORIZONTAL_ALIGNMENT_CENTER, 388, 20, CY)
	if ph == "ground":
		_c(Vector2(210, 402), "TURN THE DIAL TO CHANGE", 15, Color(AM, 0.6 + 0.4 * sin(t * 3.0)))
	else:
		var nt := str(d.get("dest_note", "")).get_slice(".", 0).strip_edges()
		var ns := 17
		var nf := UI.narrow_font()
		while ns > 11 and nf.get_string_size(nt, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x > 384.0:
			ns -= 1
		_c(Vector2(210, 402), nt, ns, Color(TX, 0.75), nf)


## The mother ship in lines
func _ship(c: Vector2) -> void:
	var a := t * 0.7
	for i in 3:
		draw_arc(c + Vector2(-6, 0), 74, 0, TAU, 60, Color(CY, 0.10), 10.0, true)
	var ell := PackedVector2Array()
	for i in 61:
		var g := TAU * i / 60.0
		ell.append(c + Vector2(-6 + cos(g) * 32.0, sin(g) * 84.0))
	draw_polyline(ell, CY, 4.0, true)
	for i in 6:
		var g2 := a + TAU * i / 6.0
		draw_line(c + Vector2(-6, 0), c + Vector2(-6 + cos(g2) * 32.0, sin(g2) * 84.0), Color(CY, 0.45), 2.0, true)
	draw_rect(Rect2(c + Vector2(-124, -13), Vector2(236, 26)), Color("#10160e"))
	draw_rect(Rect2(c + Vector2(-124, -13), Vector2(236, 26)), TX, false, 2.5)
	draw_colored_polygon(PackedVector2Array([c + Vector2(112, -24), c + Vector2(146, -9), c + Vector2(146, 9), c + Vector2(112, 24)]), Color(TX, 0.85))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-124, -20), c + Vector2(-150, -30), c + Vector2(-150, 30), c + Vector2(-124, 20)]), Color(AM, 0.9))
	for s: float in [-1.0, 1.0]:
		for i in 3:
			draw_rect(Rect2(c + Vector2(48 + i * 20, s * 52 - 22), Vector2(16, 44)), Color("#6b7a6a"), true)
			draw_rect(Rect2(c + Vector2(48 + i * 20, s * 52 - 22), Vector2(16, 44)), Color(CY, 0.7), false, 1.5)
		draw_line(c + Vector2(74, s * 13), c + Vector2(74, s * 30), TX, 2.0)
