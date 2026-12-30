class_name CockpitPanels
extends Control
## The printed faces of the cockpit's panels: engraved labels in two alphabets, scales, lines,
## round black instruments, warning stripes and the mission patches. Drawn once into one picture
## (Cockpit.ATLAS), see Cockpit.FACES for the pieces. Scratches and chips come on top of the print
## in Cockpit.PANEL_SH.

const BASE := Color("#c2bdad")         # grey-white enamel, a little yellow by now
const DARK := Color("#1d1b19")
const LINE := Color("#6f6b60")
const INK := Color("#2b2824")
const SOFT := Color("#6a5f50")
const CREAM := Color("#e9e0c8")        # print on black
const RED := Color("#9c2f24")
var hf: Font
var bf: Font
var rng := RandomNumberGenerator.new()
var only_patches := false


func _tx(p: Vector2, s: String, size := 15, col := INK, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(hf, p, s, al, w, size, col)


func _mid(p: Vector2, s: String, size := 15, col := INK, f: Font = null) -> void:
	draw_string(f if f else hf, p - Vector2(200, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, col)


## A label: what it is, and under it the same in the alphabet of the people who built it
func _two(p: Vector2, en: String, ru: String, size := 15, col := INK) -> void:
	_mid(p, en, size, col)
	_mid(p + Vector2(0, size * 0.86), ru, int(size * 0.80), Color(col, 0.62))


func _box(r: Rect2, fill: Color, line := LINE, rad := 8, w := 2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = line
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(rad)
	sb.anti_aliasing = true
	draw_style_box(sb, r)


## A field of the panel with its name in the frame line, cut into the enamel
func _group(r: Rect2, title: String) -> void:
	_box(Rect2(r.position + Vector2(1.5, 1.5), r.size), Color(0, 0, 0, 0), Color(1, 1, 1, 0.35), 8, 2)
	_box(r, Color(0, 0, 0, 0.035), Color("#57524a"), 8, 2)
	if title != "":
		var tw := hf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_rect(Rect2(r.position.x + 12, r.position.y - 4, tw + 12, 9), BASE)
		_tx(r.position + Vector2(18, 6), title, 15, INK)


func _back(r: Rect2, col := BASE) -> void:
	draw_rect(r, col)


func _stripes(r: Rect2, w := 16.0) -> void:
	draw_rect(r, Color("#c2952f"))
	var x := -r.size.y
	while x < r.size.x:
		var a := PackedVector2Array([Vector2(x, r.size.y), Vector2(x + r.size.y, 0), Vector2(x + r.size.y + w, 0), Vector2(x + w, r.size.y)])
		var c := PackedVector2Array()
		for q: Vector2 in a:
			c.append(q)
		var cl := Geometry2D.intersect_polygons(c, PackedVector2Array([Vector2.ZERO, Vector2(r.size.x, 0), r.size, Vector2(0, r.size.y)]))
		for pl: PackedVector2Array in cl:
			for i in pl.size():
				pl[i] += r.position
			draw_colored_polygon(pl, Color("#26231f"))
		x += w * 2.0


## A round instrument with a black face, a scale and a needle
func _gauge(c: Vector2, r: float, title: String, v: float, warm := false) -> void:
	draw_circle(c + Vector2(1.5, 2.5), r + 7, Color(0, 0, 0, 0.28), true, -1, true)
	draw_circle(c, r + 6, Color("#8b8779"), true, -1, true)
	draw_arc(c, r + 5, PI * 1.05, PI * 1.75, 40, Color("#dcd7c8"), 2.4, true)
	draw_circle(c, r + 2, Color("#24211e"), true, -1, true)
	draw_circle(c, r - 1, Color("#151412"), true, -1, true)
	draw_arc(c, r * 0.80, deg_to_rad(135 + 200), deg_to_rad(135 + 270), 20, Color("#b5392b") if not warm else Color("#7f9a5e"), r * 0.10, true)
	for i in 28:
		var a := deg_to_rad(135 + 270.0 * i / 27.0)
		var big := i % 3 == 0
		draw_line(c + Vector2.from_angle(a) * r * (0.68 if big else 0.79), c + Vector2.from_angle(a) * r * 0.90, CREAM if big else Color("#a39c89"), 2.4 if big else 1.2, true)
	_mid(c + Vector2(0, r * 0.64), title, int(r * 0.34), CREAM)
	var g := deg_to_rad(135 + 270.0 * v)
	draw_line(c - Vector2.from_angle(g) * r * 0.18, c + Vector2.from_angle(g) * r * 0.78, Color("#e2743a"), 3.4, true)
	draw_circle(c, r * 0.13, Color("#4a463f"), true, -1, true)
	# the light in its glass
	draw_arc(c, r * 0.72, PI * 1.10, PI * 1.42, 18, Color(1, 1, 1, 0.13), r * 0.16, true)


## An engraved plate screwed onto the panel
func _plate(r: Rect2, col: Color, en: String, ru: String, size: int, txt := CREAM) -> void:
	_box(Rect2(r.position + Vector2(1, 3), r.size), Color(0, 0, 0, 0.30), Color(0, 0, 0, 0), 4, 0)
	_box(r, col, col.lightened(0.22), 4, 2)
	for x: float in [r.position.x + 9, r.end.x - 9]:
		draw_circle(Vector2(x, r.get_center().y), 3.6, Color("#a49d8c"), true, -1, true)
		draw_line(Vector2(x - 2.5, r.get_center().y - 1.5), Vector2(x + 2.5, r.get_center().y + 1.5), Color("#3a362f"), 1.4, true)
	var m := r.get_center()
	if ru != "":
		_mid(m + Vector2(0, size * 0.02), en, size, txt, bf)
		_mid(m + Vector2(0, size * 0.72), ru, int(size * 0.66), Color(txt, 0.85))
	else:
		_mid(m + Vector2(0, size * 0.36), en, size, txt, bf)


func _draw() -> void:
	hf = UI.narrow_font()
	bf = UI.bold_font()
	rng.seed = 77
	if not only_patches:
		_mid_panel()
		_left_panel(Vector2(900, 0))
		_right_panel(Vector2(1460, 0))
		_top_panel(Vector2(0, 560))
		_desk_panel(Vector2(1000, 560))
	for i in 8:
		_patch(Vector2(100 + i * 200, 1140), i)


func _mid_panel() -> void:
	_back(Rect2(0, 0, 900, 560))
	_box(Rect2(112, 20, 676, 452), Color("#38342f"), Color("#8b8779"), 26, 3)
	_group(Rect2(28, 46, 76, 400), "MODE")
	_group(Rect2(796, 46, 78, 400), "BUS")
	var lb := [["NAV", "НАВ"], ["ATT", "ОРИЕНТ"], ["SYS", "СИСТ"], ["MAP", "КАРТА"], ["CAM", "ТВ"]]
	var rb := [["A", "СЕТЬ А"], ["B", "СЕТЬ Б"], ["AUX", "РЕЗЕРВ"], ["HTR", "ПЕЧЬ"], ["FAN", "ВЕНТ"]]
	for i in 5:
		_mid(Vector2(66, 133 + i * 74), "%s %s" % [lb[i][0], lb[i][1]], 13)
		_two(Vector2(834, 128 + i * 74), rb[i][0], rb[i][1], 16)
	var bb := [["MASTER", "ОБЩИЙ"], ["PUMP 1", "НАСОС 1"], ["PUMP 2", "НАСОС 2"], ["GEAR", "ОПОРЫ"], ["VENT", "ВЕНТ"], ["COMM", "СВЯЗЬ"], ["LOG", "ЖУРНАЛ"], ["FIRE", "ПОЖАР"], ["TEST", "ПРОВ"], ["DIM", "ЯРК"]]
	for i in 10:
		_two(Vector2(176 + i * 61, 533), bb[i][0], bb[i][1], 15)
	_stripes(Rect2(28, 470, 76, 14), 9.0)
	_mid(Vector2(66, 508), "READ ME", 15, RED)
	_mid(Vector2(66, 524), "ПРОЧТИ", 13, RED)
	_plate(Rect2(797, 466, 78, 44), Color("#37332d"), "28 V", "", 15)
	_mid(Vector2(836, 530), "MADE AT HOME", 11, SOFT)
	_mid(Vector2(836, 543), "1983", 11, SOFT)


func _left_panel(o: Vector2) -> void:
	_back(Rect2(o, Vector2(560, 560)))
	# the round tube: a ring with a compass scale
	var m := o + Vector2(280, 206)
	draw_circle(m + Vector2(2, 4), 192, Color(0, 0, 0, 0.22), true, -1, true)
	draw_circle(m, 190, Color("#38342f"), true, -1, true)
	draw_arc(m, 189, 0, TAU, 120, Color("#8b8779"), 3.0, true)
	for i in 72:
		var a := TAU * i / 72.0
		draw_line(m + Vector2.from_angle(a) * (171 if i % 9 == 0 else 176), m + Vector2.from_angle(a) * 184, CREAM if i % 9 == 0 else Color("#9a937f"), 2.6 if i % 9 == 0 else 1.4, true)
	_group(Rect2(o + Vector2(20, 60), Vector2(62, 300)), "SCAN")
	var a2 := [["RNG", "ДАЛЬН"], ["ANIM", "ЗВЕРИ"], ["SITE", "МЕСТА"], ["WX", "ПОГОДА"]]
	for i in 4:
		_two(o + Vector2(51, 130 + i * 72), a2[i][0], a2[i][1], 14)
	_group(Rect2(o + Vector2(76, 410), Vector2(318, 134)), "SOUND  ЗВУК")
	var kn := [["VOLUME", "ГРОМК"], ["TUNE", "ЧАСТОТА"], ["SQUELCH", "ШУМ"]]
	for i in 3:
		var c := o + Vector2(130 + i * 108, 462)
		for j in 11:
			var g := deg_to_rad(140 + 26.0 * j)
			draw_line(c + Vector2.from_angle(g) * 40, c + Vector2.from_angle(g) * (49 if j % 5 == 0 else 45), INK, 2.4 if j % 5 == 0 else 1.6, true)
		_two(o + Vector2(130 + i * 108, 522), kn[i][0], kn[i][1], 14)
	# loudspeaker: little holes
	for y in 6:
		for x in 7:
			var p := o + Vector2(424 + x * 14 + (y % 2) * 7, 470 + y * 12)
			if p.distance_to(o + Vector2(470, 500)) < 42:
				draw_circle(p, 3.8, Color("#1b1917"), true, -1, true)
				draw_arc(p, 4.0, 0.4, 2.6, 8, Color(1, 1, 1, 0.5), 1.2, true)
	_mid(o + Vector2(470, 440), "SPEAKER", 13, SOFT)
	_gauge(o + Vector2(518, 96), 30, "O2", 0.72, true)
	_gauge(o + Vector2(526, 200), 28, "BAR", 0.55, true)
	_gauge(o + Vector2(518, 304), 30, "CO2", 0.20)


func _right_panel(o: Vector2) -> void:
	_back(Rect2(o, Vector2(560, 560)))
	_box(Rect2(o + Vector2(92, 20), Vector2(376, 374)), Color("#38342f"), Color("#8b8779"), 30, 3)
	_gauge(o + Vector2(46, 96), 30, "FUEL", 0.80, true)
	_gauge(o + Vector2(46, 200), 30, "H2O", 0.64, true)
	_gauge(o + Vector2(46, 304), 30, "VOLT", 0.58, true)
	_group(Rect2(o + Vector2(480, 60), Vector2(62, 300)), "GO")
	var a := [["ENG", "ДВИГ"], ["GUID", "НАВЕД"], ["GEAR", "ОПОРЫ"], ["RCS", "СОПЛА"]]
	for i in 4:
		_mid(o + Vector2(511, 137 + i * 72), str(a[i][0]), 14)
	_group(Rect2(o + Vector2(132, 402), Vector2(260, 146)), "")
	var kb := ["1", "2", "3", "А", "4", "5", "6", "Б", "7", "8", "9", "ВВОД"]
	for i in 12:
		_mid(Vector2(1640 + (i % 6) * 60, 1090 + (i / 6) * 60), kb[i], 34 if kb[i].length() < 2 else 20, INK, bf)
	_mid(o + Vector2(66, 408), "STAR CODE", 15, INK)
	_mid(o + Vector2(66, 421), "КОД ЗВЕЗДЫ", 12, SOFT)
	for i in 5:
		_tx(o + Vector2(32, 444 + i * 20), ["01  PEB", "02  GLA", "03  MYC", "04  AQU", "05  VER"][i], 14, SOFT)


func _top_panel(o: Vector2) -> void:
	_back(Rect2(o, Vector2(1000, 420)))
	var rows := [["CABIN", "HEAT", "AIR", "LIGHT", "WATER", "GALLEY", "LOCK A", "LOCK B", "SEAL", "PURGE", "DRAIN", "SPARE"],
		["IGN 1", "IGN 2", "IGN 3", "GIMBAL", "TANK L", "TANK R", "CROSS", "VALVE", "CHILL", "ARM", "SAFE", "ABORT"],
		["RADIO", "BEACON", "RADAR", "STROBE", "LAMP L", "LAMP R", "CAM", "TAPE", "CLOCK", "KETTLE", "MUSIC", "???"]]
	var ru := [["КАБИНА", "НАГРЕВ", "ВОЗДУХ", "СВЕТ", "ВОДА", "КУХНЯ", "ШЛЮЗ А", "ШЛЮЗ Б", "ЗАТВОР", "ПРОДУВ", "СЛИВ", "ЗАПАС"],
		["ЗАЖ 1", "ЗАЖ 2", "ЗАЖ 3", "КАРДАН", "БАК Л", "БАК П", "ПЕРЕЛ", "КЛАПАН", "ОХЛ", "ВЗВОД", "ПРЕДОХР", "ОТБОЙ"],
		["РАДИО", "МАЯК", "РЛС", "МИГАЛКА", "ФАРА Л", "ФАРА П", "ТВ", "ЛЕНТА", "ЧАСЫ", "ЧАЙНИК", "МУЗЫКА", "???"]]
	var t := ["LIFE SUPPORT   ЖИЗНЕОБЕСПЕЧЕНИЕ", "ENGINE   ДВИГАТЕЛЬ", "ELECTRIC   ЭЛЕКТРОПИТАНИЕ"]
	for j in 3:
		_group(Rect2(o + Vector2(24, 48 + j * 118), Vector2(952, 104)), t[j])
		for i in 12:
			var x := 96 + i * 73.5
			_mid(o + Vector2(x, 80 + j * 118), "ВКЛ", 11, SOFT)
			var hot := str(rows[j][i]) in ["ABORT", "PURGE", "ARM"]
			_two(o + Vector2(x, 137 + j * 118), str(rows[j][i]), str(ru[j][i]), 14, RED if hot else INK)
	_mid(o + Vector2(500, 28), "CHECK TWICE, FLY ONCE     ПРОВЕРЬ ДВАЖДЫ, ЛЕТИ ОДИН РАЗ", 16, SOFT)


func _desk_panel(o: Vector2) -> void:
	_back(Rect2(o, Vector2(1040, 420)))
	# launch
	_stripes(Rect2(o + Vector2(606, 92), Vector2(220, 216)), 18.0)
	_box(Rect2(o + Vector2(626, 112), Vector2(180, 176)), DARK, Color("#0d0e10"), 6, 2)
	_plate(Rect2(o + Vector2(624, 320), Vector2(184, 52)), RED, "LAUNCH", "ПУСК", 25)
	# destination
	_group(Rect2(o + Vector2(396, 60), Vector2(166, 300)), "COURSE  КУРС")
	var c := o + Vector2(470, 196)
	for i in 9:
		var g := -PI * 0.5 + TAU * i / 9.0
		draw_circle(c + Vector2.from_angle(g) * 76, 5.0 if i == 0 else 3.6, RED if i == 0 else INK, true, -1, true)
	_mid(o + Vector2(470, 104), "SHIP", 16, RED)
	_two(o + Vector2(478, 304), "TURN", "КРУТИТЬ", 16)
	# crew switches
	_group(Rect2(o + Vector2(246, 60), Vector2(138, 300)), "CREW  ЭКИПАЖ")
	var a := [["LAB", "ЛАБ"], ["WIPER", "СТЕКЛО"], ["LIGHT", "СВЕТ"]]
	for i in 3:
		_tx(o + Vector2(251, 118 + i * 88), str(a[i][0]), 15, INK)
		_tx(o + Vector2(251, 131 + i * 88), str(a[i][1]), 12, SOFT)
	_two(o + Vector2(594, 368), "CALL SHIP", "ВЫЗОВ", 14)
	# stick and throttle
	_group(Rect2(o + Vector2(22, 120), Vector2(168, 236)), "ATTITUDE  КРЕН")
	_group(Rect2(o + Vector2(850, 82), Vector2(168, 300)), "THRUST  ТЯГА")
	for i in 6:
		var y := 340.0 - i * 42.0
		draw_line(o + Vector2(866, y), o + Vector2(882, y), INK, 2.4)
		_tx(o + Vector2(988, y + 6), str(i * 20), 16, RED if i == 5 else INK)
	_mid(o + Vector2(104, 384), "PULL UP TO GO UP", 14, SOFT)
	_mid(o + Vector2(520, 402), "HOLD ON TO YOUR ANIMALS     ДЕРЖИТЕ ЗВЕРЕЙ", 15, SOFT)
	_mid(o + Vector2(470, 40), "К СОЛНЦУ   КАПСУЛА 01", 15, SOFT)


## An embroidered patch: the planet, its stars and its name
func _patch(c: Vector2, i: int) -> void:
	var pl := Game.planet(i)
	if pl.is_empty():
		return
	var got := Game.conquered >= i
	var col := Color(pl["color"])
	if not got:
		# only the velcro where it will go
		draw_circle(c, 86, Color("#4b4740"), true, -1, true)
		for k in 9:
			draw_arc(c, 10.0 + k * 8.5, 0, TAU, 40, Color("#3b3832"), 2.5, true)
		_mid(c + Vector2(0, 11), "?", 32, Color("#857e6e"), bf)
		return
	draw_circle(c, 92, col.darkened(0.50), true, -1, true)
	draw_circle(c, 84, Color("#d9d0b8"), true, -1, true)
	draw_circle(c, 78, Color("#2a2f36"), true, -1, true)
	# rays behind the planet, as on every badge of that time
	for k in 12:
		var g0 := -PI + PI * k / 12.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 24), c + Vector2(0, 24) + Vector2.from_angle(g0) * 74, c + Vector2(0, 24) + Vector2.from_angle(g0 + PI / 24.0) * 74]), Color("#8f3a2c"))
	draw_arc(c, 81, 0, TAU, 80, Color("#d9d0b8"), 7.0, true)
	rng.seed = 300 + i * 17
	var pc := c + Vector2(0, 4)
	draw_circle(pc, 40, col.darkened(0.45), true, -1, true)
	draw_circle(pc + Vector2(-5, -5), 33, col, true, -1, true)
	draw_circle(pc + Vector2(-12, -12), 19, col.lightened(0.25), true, -1, true)
	draw_arc(pc, 56, deg_to_rad(160), deg_to_rad(380), 40, Color("#d3a04c"), 5.0, true)
	var q := pc + Vector2.from_angle(deg_to_rad(380)) * 56
	draw_colored_polygon(PackedVector2Array([q + Vector2(9, -12), q + Vector2(9, 9), q + Vector2(-10, 2)]), Color("#e9e0c8"))
	_box(Rect2(c + Vector2(-68, 42), Vector2(136, 34)), Color("#8f2f24"), Color("#d9d0b8"), 4, 3)
	_mid(c + Vector2(0, 66), str(pl["name"]).to_upper(), 20, Color("#f0e6cd"), bf)
	# stitches
	for k in 64:
		var g := TAU * k / 64.0
		draw_line(c + Vector2.from_angle(g) * 85.0, c + Vector2.from_angle(g + 0.05) * 91.0, col.lightened(0.18), 2.0, true)
