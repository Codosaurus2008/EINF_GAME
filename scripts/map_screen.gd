class_name MapScreen
extends Control
## The galaxy map: from the asteroid belt at the bottom, planet by planet, to the sun.
## Click a planet to see its animals, how they adapted and its strength.
## Your spaceship waits next to the planet you are freeing now. The Army button flies the
## camera into the ship (its interior = ArmyScreen, embedded here); Back flies out again.

const SUN_C := Vector2(640, 30)
const ANGLES := [115.0, 62.0, 120.0, 60.0, 122.0, 58.0, 125.0, 55.0]   # where each planet sits on its orbit
const RADII := [32.0, 43.0, 37.0, 42.0, 40.0, 38.0, 42.0, 35.0, 80.0]

var main                     # the Main node (for switching screens)
var stars: Array
var sky: ColorRect
var planets: Control                       # the globes (moves with the camera)
var globes: Array = []
var marks: Control                         # names, rings, the ship: above the globes
var t := 0.0
var deck_i := 0
var selected := -1
var hovered := -1

var info_panel: PanelContainer
var info_box: VBoxContainer
var goal_label: Label

# ---- camera and the trip into the ship
const SCREEN_C := Vector2(640, 360)
const SHIP_W := 128.0                      # ship width on the map (world units = map pixels)
const SHIP_ASPECT := 520.0 / 1200.0
const COCKPIT_UV := Vector2(0.784, 0.325)  # where the camera flies in (on the ship picture)
const NOZZLES_UV := [Vector2(0.03, 0.42), Vector2(0.03, 0.56)]
const ZOOM_TIME := 1.3                     # seconds for the whole move in (and out)
const ZOOM_END := 85.0                     # zoom at the end: the cockpit window is as wide as the screen
const TURN_DEG := 70.0                     # how far the ship turns its nose up towards the viewer
const TURN_SQUASH := 0.55                  # the ship looks shorter while its nose points at us
# One continuous move (trip 0..1):
#   0.00-0.27  the ship turns quickly (about 0.35 s): nose up and foreshortened, front window to us
#   0.12-1.00  the camera zooms into the front window (overlaps the turn, speeds up, then settles)
#   0.50-0.90  the interior appears inside the window and grows with the same zoom
const T_TURN := Vector2(0.0, 0.27)
const T_ZOOM := Vector2(0.12, 1.0)
const T_INTERIOR := Vector2(0.50, 0.90)
var cam_c := SCREEN_C                      # map point shown in the middle of the screen
var cam_z := 1.0
var cam_roll := 0.0                        # camera roll around the viewing axis (radians)
var saved_cam_c := SCREEN_C
var saved_cam_z := 1.0
var saved_cam_roll := 0.0
var ship_state := "map"                    # map, flying_in, ship, flying_out
var trip := 0.0                            # 0 = map view, 1 = inside the ship
var trip_start_screen := Vector2.ZERO      # where the ship's centre was on screen when the move began
var interior: ArmyScreen = null
var spare: ArmyScreen = null              # the same hall while you are not in it
var spare_t := 0
var veil: Control = null                   # soft edges over the growing interior (hides its border)
var veil_rect := Rect2()
var veil_k := 0.0
var ship_alpha := 1.0
var ship_turn := 0.0                       # extra rotation of the ship sprite during the move
var ship_squash := 1.0                     # length of the sprite (1 = normal)
var dim := 0.0                             # the map darkens a little while the interior appears
var portrait: ShipModel.Portrait
var ship_tex: Texture2D


var map_guide: Button = null
var ship_guide: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	stars = Art.make_stars(260, Vector2(1280, 720), 7)
	# (Dec 23) the sky, the turning globes and the ship are layers of their own, back to front
	sky = Cosmos.sky(Vector2(SUN_C.x / 1280.0, SUN_C.y / 720.0), 1.0, Vector2(0.24, 0.50))
	(sky.material as ShaderMaterial).set_shader_parameter("bright", 0.62)
	sky.show_behind_parent = true
	add_child(sky)
	planets = Control.new()
	planets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(planets)
	for n in Game.PLANETS.size():
		var id := str(Game.PLANETS[n]["id"])
		var p := planet_pos(n)
		var to_sun := (SUN_C - p).normalized()
		var g := Cosmos.globe(id, RADII[n] * (1.0 if n == Game.SUN else 1.12), Vector3(to_sun.x, to_sun.y, 0.62))
		g.position = p
		planets.add_child(g)
		globes.append(g)
	marks = Control.new()
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	add_child(marks)
	_light_planets()
	main.make_top_bar(self, "map")

	info_panel = UI.panel()
	info_panel.custom_minimum_size = Vector2(320, 0)
	add_child(info_panel)
	UI.pin_top_right(info_panel, 22.0, 78.0)
	info_box = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 8)
	info_box.custom_minimum_size = Vector2(296, 0)
	info_panel.add_child(info_box)
	info_box.child_entered_tree.connect(func(n: Node): _tame.call_deferred(n))

	map_guide = UI.guide_button(self, "Welcome to Sunward",
		"A shadow has no light of its own. The Umbra live by standing between the worlds and the Sun, and they use the animals for what they can do. Some animals got away to Pebble - and would not leave your ship again. So you fly: free the planets one by one, up to the Sun.\n\n·  Click a planet to see it. The next one to free has a Free! button: that starts a battle.\n·  On a freed planet you land, catch animals and set up a shard mine.\n·  Crew: the hall of your ship - your creatures wait there. Feed them, combine them in the hybreeding lab.\n\nThe small (i) buttons explain more.",
		UI.GOLD, Vector2(1166, 676), Vector2(906, 360), 350.0)
	goal_label = UI.label("", 15, UI.SOFT)       # (the goal is in the page's (i) now)
	goal_label.position = Vector2(20, 690)
	add_child(goal_label)
	# (Dec 24) the ship is a real model: its picture is taken anew all the time (the ring turns)
	var por := ShipModel.Portrait.new()
	add_child(por)
	ship_tex = por.get_texture()
	portrait = por

	selected = min(Game.conquered + 1, Game.SUN)
	_show_info(selected)


## Distance step d = 1 (closest to the sun) ... 8 (asteroid belt)
func orbit_axes(n: int) -> Vector2:
	var d := Game.SUN - n
	return Vector2(90.0 + d * 72.0, 50.0 + d * 76.0)


func planet_pos(n: int) -> Vector2:
	if n == Game.SUN:
		return SUN_C
	var ax := orbit_axes(n)
	var a := deg_to_rad(ANGLES[n])
	return SUN_C + Vector2(cos(a) * ax.x, sin(a) * ax.y)


var crew_ready := false
var quiet := 0.0                     # so long you have not moved the mouse
var mouse_was := Vector2.ZERO
var asked := -1                      # this planet's Umbra have been asked for

## While you look at the map the creatures of your crew are built, then the Umbra of the planet you have
## chosen, so that the hall and the battle can begin at once (CrewBank)
var ck_wait := 0.0
func _ahead(delta: float) -> void:
	var m := get_local_mouse_position()
	quiet = 0.0 if m.distance_to(mouse_was) > 2.0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else quiet + delta
	mouse_was = m
	CrewBank.rest = ship_state.begins_with("flying") or quiet < 0.2      # (never while the mouse moves)
	if ship_state != "map":
		return
	if quiet > 0.7 and Cockpit.spare.size() < 2 and ck_wait <= 0.0:
		Cockpit.stock(self)
		ck_wait = 0.6
		return
	ck_wait -= delta
	if spare == null and quiet > 1.0 and CrewBank.quiet() and deck_i >= 3:
		_hall()
		spare_t = 5
	elif spare_t > 0:                    # (it draws a few pictures behind the map, then it sleeps)
		spare_t -= 1
		if spare_t == 0:
			spare.sleep(true)
	if quiet > 0.5 and asked != selected and spare != null and CrewBank.quiet() and _status(selected) == "next":
		asked = selected
		CrewBank.wish(Game.enemy_wave(selected, 1).map(func(w: Array) -> Dictionary: return w[0]) + Game.units.slice(0, 6))


func _process(delta: float) -> void:
	t += delta
	# (the big deck inside the ship is built ahead, a piece per moment: flying in stays smooth)
	if deck_i < 3 and int(t * 3.0) > deck_i:
		var t0 := Time.get_ticks_usec()
		Hangar.build_static(deck_i)
		Prof.took("deck %d" % deck_i, t0)
		deck_i += 1
	# (Dec 25) what you may want next is read in the background: your creatures, the planet you look at
	if t > 0.8:
		if not crew_ready:
			crew_ready = true
			CreatureSprites.inst()
			CrewBank.fetch()
			CrewBank.wish(Game.units)
			Commission.warm_up(main)
		else:
			_ahead(delta)
		ArtList.pump()
	if ship_state == "flying_in" or ship_state == "flying_out":
		_advance_trip(delta)
	hovered = -1
	if ship_state == "map":
		var m := to_world(get_local_mouse_position())
		for n in Game.PLANETS.size():
			if m.distance_to(planet_pos(n)) < RADII[n] + 10:
				hovered = n
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hovered >= 0 else Control.CURSOR_ARROW
	var inside := ship_state == "ship"
	sky.visible = not inside
	planets.visible = not inside
	marks.visible = not inside
	portrait.on = not inside
	if not inside:
		portrait.fit(SHIP_W * cam_z * get_window().size.x / 1280.0)
		planets.position = to_screen(Vector2.ZERO)
		planets.rotation = cam_roll
		planets.scale = Vector2.ONE * cam_z
		planets.modulate.a = clampf(1.0 - (cam_z - 14.0) / 30.0, 0.0, 1.0)
		(sky.material as ShaderMaterial).set_shader_parameter("shift", (cam_c - SCREEN_C) * 0.00006)
		queue_redraw()
		marks.queue_redraw()


## Free planets shine; those the Umbra hold are wrapped in its smoke
func _light_planets() -> void:
	for n in globes.size():
		var st := _status(n)
		var g: Control = globes[n]
		if n == Game.SUN:
			continue
		Cosmos.set_param(g, "umbra", 0.0 if st == "united" else (0.72 if st == "next" else 1.0))
		Cosmos.set_param(g, "dimmed", 0.0 if st != "locked" else 0.18)


func _gui_input(event: InputEvent) -> void:
	if ship_state != "map":
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and hovered >= 0:
		selected = hovered
		_show_info(selected)


# ================================================================== camera + the ship on the map
## map point -> screen point and back (the camera: cam_c in the middle, zoomed by cam_z)
func to_screen(p: Vector2) -> Vector2:
	return ((p - cam_c) * cam_z).rotated(cam_roll) + SCREEN_C


func to_world(p: Vector2) -> Vector2:
	return (p - SCREEN_C).rotated(-cam_roll) / cam_z + cam_c


## The planet being freed right now (the Sun at the end)
func active_planet() -> int:
	return clampi(Game.conquered + 1, 1, Game.SUN)


## The ship orbits close to the active planet: just above it (slightly to one side), with a small
## gap over the planet and its NEXT label. If there is no room above (under the top bar) it orbits
## below. Of the possible spots it takes the one furthest from other planets and their names.
## Returns [centre, rotation in radians].
const SHIP_GAP := 36.0          # from the planet surface to the ship centre (above): belly about 12 px over the planet
const SHIP_GAP_BELOW := 62.0    # below the planet the name labels need room
const SHIP_LEAN := 22.0         # degrees off straight above/below
const SHIP_MAX_TILT := 18.0     # the ship never tilts more than this from horizontal

func ship_place() -> Array:
	var n := active_planet()
	var p := planet_pos(n)
	var r: float = RADII[n]
	# try above/below, leaning left/right; keep the spot with the most room to the other planets
	var best := p
	var best_score := -INF
	for above: bool in [true, false]:
		if above and p.y - (r + SHIP_GAP) - 22.0 < 64.0:
			continue            # no room under the top bar
		for lean_side: float in [-2.0, -1.0, 0.0, 1.0, 2.0]:
			var lean := deg_to_rad(SHIP_LEAN) * lean_side
			var dir := Vector2(sin(lean), -cos(lean)) if above else Vector2(sin(lean), cos(lean))
			var c := p + dir * (r + (SHIP_GAP if above else SHIP_GAP_BELOW))
			var score := 80.0 if above else 0.0        # above the planet looks best
			var room := INF
			for m in Game.PLANETS.size():
				if m != n:
					var q := planet_pos(m)
					# other planets and the two text lines under them
					room = minf(room, c.distance_to(q) - RADII[m] - SHIP_W * 0.5)
					# (Dec 22) the name and element lines as a box, not a point - the ship lay on them
					var lab := Rect2(q.x - 70.0, q.y + RADII[m] - 2.0, 140.0, 46.0)
					var dx := maxf(maxf(lab.position.x - c.x, 0.0), c.x - lab.end.x)
					var dy := maxf(maxf(lab.position.y - c.y, 0.0), c.y - lab.end.y)
					room = minf(room, Vector2(dx, dy).length() - SHIP_W * 0.55)
			# its own name, element and ATTACK tag under the planet
			var own := Rect2(p.x - 70.0, p.y + r, 140.0, 62.0)
			var odx := maxf(maxf(own.position.x - c.x, 0.0), c.x - own.end.x)
			var ody := maxf(maxf(own.position.y - c.y, 0.0), c.y - own.end.y)
			room = minf(room, Vector2(odx, ody).length() - SHIP_W * 0.3)
			score += minf(room, 60.0) * (2.0 if room < 0.0 else 1.0)
			if score > best_score:
				best_score = score
				best = c
	return [best, ship_rotation(p, best)]


## Rotation of the ship sprite at orbit position c around planet centre p.
## The sprite's nose points along +x (rotation 0). The orbit tangent is the radius turned by
## 90 degrees (clockwise on screen); that also turns the ship's belly towards the planet.
## The angle is then limited so the ship stays mostly horizontal.
func ship_rotation(p: Vector2, c: Vector2) -> float:
	var radial := (c - p).normalized()
	var tangent := Vector2(-radial.y, radial.x)
	var a := tangent.angle()
	var limit := deg_to_rad(SHIP_MAX_TILT)
	if absf(a) <= PI / 2.0:
		return clampf(a, -limit, limit)                      # flying to the right
	var dev := wrapf(a - PI, -PI, PI)                         # flying to the left
	return PI + clampf(dev, -limit, limit)


func ship_size() -> Vector2:
	return Vector2(SHIP_W, SHIP_W * SHIP_ASPECT)


## A point on the ship picture (uv 0..1) in map coordinates (the ship gently floats on its orbit)
func ship_point(uv: Vector2) -> Vector2:
	var pl := ship_place()
	var c: Vector2 = pl[0]
	var rot: float = pl[1]
	var sz := ship_size()
	var local := Vector2((uv.x - 0.5) * sz.x * ship_squash, (uv.y - 0.5) * sz.y + _bob())
	return c + local.rotated(rot + ship_turn)


func _bob() -> float:
	return sin(t * 1.4) * 1.6 if ship_state == "map" else 0.0


func _draw_ship() -> void:
	var ci := marks
	var pl := ship_place()
	var rot: float = pl[1]
	if ship_alpha <= 0.001:
		return
	var fwd := Vector2.RIGHT.rotated(rot + ship_turn + cam_roll)      # direction of flight (on screen)
	var across := Vector2.DOWN.rotated(rot + ship_turn + cam_roll)    # across the ship (towards the planet)
	var sz := ship_size()
	var c := ship_point(Vector2(0.5, 0.5))
	var sc := to_screen(c)
	# engine flames (behind the ship)
	for uv in NOZZLES_UV:
		var nz := to_screen(ship_point(uv))
		var flick := 0.8 + 0.2 * sin(t * 30.0 + uv.y * 9.0)
		var back := -fwd * sz.x * 0.16 * flick * cam_z * ship_squash
		var hw := across * sz.y * 0.055 * cam_z
		# (Dec 24) soft flames: hot at the nozzle, fading out behind
		for q: Array in [[1.55, 1.5, Color(1.0, 0.40, 0.10, 0.30)], [1.0, 1.0, Color(1.0, 0.62, 0.22, 0.55)], [0.5, 0.6, Color(1.0, 0.95, 0.80, 0.95)]]:
			var tip := nz + back * float(q[0])
			var w := hw * float(q[1])
			var c0: Color = q[2]
			c0.a *= ship_alpha
			ci.draw_primitive(PackedVector2Array([nz - w, nz + w, tip]), PackedColorArray([c0, c0, Color(c0, 0.0)]), PackedVector2Array())
		for g in 5:
			ci.draw_circle(nz, sz.y * (0.17 - g * 0.03) * cam_z, Color(1.0, 0.55, 0.18, 0.10 * ship_alpha), true, -1.0, true)
	if ship_tex != null:
		ci.draw_set_transform(sc, rot + ship_turn + cam_roll, Vector2(cam_z * ship_squash, cam_z))
		ci.draw_texture_rect(ship_tex, Rect2(-sz / 2.0, sz), false, Color(1, 1, 1, ship_alpha))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:   # simple stand-in if the picture is missing
		ci.draw_set_transform(sc, rot + ship_turn + cam_roll, Vector2(cam_z * ship_squash, cam_z))
		ci.draw_rect(Rect2(-sz / 2.0, sz), Color("#1d1b18"))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# a small label on the outer side of the ship while on the map
	if false and cam_z < 1.5 and ship_state == "map":     # (Dec 22: lay over the planet names)
		var lp := sc - across * (sz.y * 0.5 + 18.0) + Vector2(-60, 5)
		ci.draw_string_outline(UI.font(), lp, "Your ship", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, 4, Color(0, 0, 0, 0.8))
		ci.draw_string(UI.font(), lp, "Your ship", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, UI.CYAN)


# ================================================================== flying into / out of the ship
## One quick move: the ship turns its nose (front window) towards the viewer, the camera zooms
## straight into that window, and the interior picture grows out of the window and fades in.
func enter_ship() -> void:
	if ship_state != "map":
		return
	saved_cam_c = cam_c
	saved_cam_z = cam_z
	saved_cam_roll = cam_roll
	trip_start_screen = to_screen(ship_point(Vector2(0.5, 0.5)))
	trip = 0.0
	ship_state = "flying_in"
	Snd.music("hall", 3.0)
	_close_planet_ui(true)
	if spare == null:
		_hall()
	else:
		spare.sleep(false)
	interior = spare
	spare = null
	veil = Control.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.draw.connect(_draw_veil)
	add_child(veil)
	move_child(veil, interior.get_index() + 1)              # just above the interior
	_apply_trip()


## The hall of the crew, still unseen (Dec 25: it is made while you look at the map, and kept when you
## leave it - flying into the ship does not have to wait for it)
func _hall() -> void:
	spare = ArmyScreen.new()
	spare.main = main
	spare.embedded = true
	spare.on_back = leave_ship
	spare.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spare.pivot_offset = SCREEN_C
	spare.modulate.a = 0.0
	spare.visible = false
	spare.interactive = false
	add_child(spare)
	move_child(spare, marks.get_index() + 1)          # above the map, below the top bar


func leave_ship() -> void:
	if ship_state != "ship":
		return
	if interior != null:
		interior.interactive = false
		interior.close_popups()
	ship_state = "flying_out"
	Snd.music("orbit", 3.0)
	if ship_guide != null and is_instance_valid(ship_guide):
		ship_guide.visible = false
	_apply_trip()


func _ease(x: float) -> float:          # smooth start and smooth stop
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


func _part(a: float, b: float) -> float:    # where trip is inside [a, b], 0..1
	return clampf((trip - a) / (b - a), 0.0, 1.0)


func _advance_trip(delta: float) -> void:
	# (Dec 18) a slow frame must not make the flight jump ahead - at most a 30th of a second per
	# frame: always a continuous movement
	delta = minf(delta, 1.0 / 30.0)
	var dir := 1.0 if ship_state == "flying_in" else -1.0
	trip = clampf(trip + dir * delta / ZOOM_TIME, 0.0, 1.0)
	_apply_trip()
	if ship_state == "flying_in" and trip >= 1.0:
		ship_state = "ship"
		interior.interactive = true
		queue_redraw()
		if ship_guide == null or not is_instance_valid(ship_guide):
			ship_guide = UI.guide_button(self, "Your ship",
			"Your crew lives here. Click a creature to see it, feed it with shards (4 feedings = 1 level) or sell it.\n\n·  The fusion lab (or your capsule on a planet) fuses 3 of its animals into a creature.\n·  Hybreeding: two creatures of level 4 or more make a hybrid with both elements.",
			UI.CYAN, Vector2(1166, 676), Vector2(876, 440), 380.0)
		ship_guide.visible = true
		map_guide.visible = false
	elif ship_state == "flying_out" and trip <= 0.0:
		ship_state = "map"
		map_guide.visible = true
		if ship_guide != null and is_instance_valid(ship_guide):
			ship_guide.visible = false
		cam_c = saved_cam_c
		cam_z = saved_cam_z
		cam_roll = saved_cam_roll
		dim = 0.0
		ship_turn = 0.0
		ship_squash = 1.0
		if interior != null:
			interior.sleep(true)
			spare = interior
			interior = null
		if veil != null:
			veil.queue_free()
			veil = null
		_close_planet_ui(false)


func _apply_trip() -> void:
	var pl := ship_place()
	var ship_rot: float = pl[1]
	# 1. quick turn of the ship around its centre: nose up towards the viewer (2D hint only)
	var tt := _ease(_part(T_TURN.x, T_TURN.y))
	var nose_up := -1.0 if Vector2.RIGHT.rotated(ship_rot).x >= 0.0 else 1.0
	ship_turn = deg_to_rad(TURN_DEG) * nose_up * tt
	ship_squash = lerpf(1.0, TURN_SQUASH, tt)
	# 2. zoom into the front window: even in log scale, speeding up then settling
	var z := _ease(_part(T_ZOOM.x, T_ZOOM.y))
	cam_z = exp(lerpf(log(saved_cam_z), log(ZOOM_END), z))
	cam_roll = saved_cam_roll
	# the camera follows the ship's centre first (it turns around its centre), then the window,
	# and brings it to the middle of the screen
	var f := _ease(_part(0.0, 0.6))
	var target := ship_point(Vector2(0.5, 0.5)).lerp(ship_point(COCKPIT_UV), f)
	var on_screen := trip_start_screen.lerp(SCREEN_C, f)
	cam_c = target - (on_screen - SCREEN_C).rotated(-cam_roll) / cam_z
	var window_on_screen := to_screen(ship_point(COCKPIT_UV))
	# 3. the interior sits in the window, upright, and grows exactly like the zoom
	var k := _ease(_part(T_INTERIOR.x, T_INTERIOR.y))
	dim = k * 0.6
	if interior != null:
		interior.modulate.a = k
		var s := cam_z / ZOOM_END
		interior.scale = Vector2(s, s)
		interior.position = window_on_screen - SCREEN_C     # centred on the front window
		interior.rotation = 0.0
		interior.visible = k > 0.001
		veil_rect = Rect2(window_on_screen - SCREEN_C * s, Vector2(1280, 720) * s)
		veil_k = k
		if veil != null:
			veil.queue_redraw()
	var ui_a := 1.0 - _part(0.0, 0.15)
	info_panel.modulate.a = ui_a
	goal_label.modulate.a = ui_a
	queue_redraw()


## Feathered edges and a soft glass glow over the interior while it grows out of the window,
## so its rectangular border never shows. They vanish when the interior fills the screen.
func _draw_veil() -> void:
	if veil_k <= 0.0 or veil_k >= 1.0 or veil == null:
		return
	var r := veil_rect
	var fw := minf(r.size.x, r.size.y) * 0.32 * sqrt(1.0 - veil_k)
	var edge := Color(0.050, 0.046, 0.040, veil_k)          # same alpha as the interior: its border disappears
	var clear := Color(0.050, 0.046, 0.040, 0.0)
	var o := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var i := [r.position + Vector2(fw, fw), Vector2(r.end.x - fw, r.position.y + fw), r.end - Vector2(fw, fw), Vector2(r.position.x + fw, r.end.y - fw)]
	for k in 4:
		var a: Vector2 = o[k]
		var b: Vector2 = o[(k + 1) % 4]
		var ib: Vector2 = i[(k + 1) % 4]
		var ia: Vector2 = i[k]
		veil.draw_polygon(PackedVector2Array([a, b, ib, ia]), PackedColorArray([edge, edge, clear, clear]))
	# light on the glass
	var g := sin(veil_k * PI)
	Art.glow(veil, r.get_center(), r.size.x * 0.45, Color(1.0, 0.84, 0.6, 0.25 * g), 0.4)


func _close_planet_ui(hidden_ui: bool) -> void:
	info_panel.visible = not hidden_ui
	goal_label.visible = not hidden_ui
	info_panel.modulate.a = 1.0
	goal_label.modulate.a = 1.0


## Stars rushing past while flying (stronger the faster the zoom changes)
func _draw_flight_streaks() -> void:
	if ship_state != "flying_in" and ship_state != "flying_out":
		return
	var speed := sin(_part(T_ZOOM.x, 0.8) * PI) * 0.6 * (1.0 - dim)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 80:
		var a := rng.randf() * TAU
		var d0 := fmod(rng.randf() * 700.0 + t * 900.0 * (1.0 if ship_state == "flying_in" else -1.0), 700.0)
		if d0 < 0.0:
			d0 += 700.0
		var p0 := SCREEN_C + Vector2(cos(a), sin(a)) * d0
		var p1 := SCREEN_C + Vector2(cos(a), sin(a)) * (d0 + 40.0 * speed)
		marks.draw_line(p0, p1, Color(0.95, 0.90, 0.80, 0.5 * speed), 1.5, true)


func _draw() -> void:
	if ship_state == "ship":
		return                 # the interior covers everything
	var base_xf := Transform2D(cam_roll, Vector2(cam_z, cam_z), 0.0, SCREEN_C - (cam_c * cam_z).rotated(cam_roll))
	draw_set_transform_matrix(base_xf)
	_chart()
	# orbits: hair-thin, brighter on the side of the sunlit road you have freed
	for n in Game.SUN:
		var ax := orbit_axes(n)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var free := n <= Game.conquered
		var at := deg_to_rad(ANGLES[n])
		for k in 129:
			var a := TAU * k / 128.0
			pts.append(SUN_C + Vector2(cos(a) * ax.x, sin(a) * ax.y))
			# a comet's tail of light behind every planet
			var back := fposmod(at - a, TAU) / TAU
			var tail := exp(-back * 5.0)
			cols.append(Color(1.0, 0.84, 0.6, 0.05 + 0.5 * tail) if free else Color(0.88, 0.84, 0.74, 0.08 + 0.12 * tail))
		draw_polyline_colors(pts, cols, 1.6 if free else 1.1, true)
	# asteroid belt along the outermost orbit
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var belt := orbit_axes(0)
	for i in 420:
		var a := rng.randf() * PI + sin(t * 0.004) * 0.05
		var w := rng.randfn() * 9.0
		var p := SUN_C + Vector2(cos(a) * (belt.x + w * 1.2), sin(a) * (belt.y + w))
		var l := rng.randf_range(0.25, 0.85)
		var big := rng.randf()
		if big > 0.80:
			# real rocks, slowly tumbling, lit by the Sun
			var rs := lerpf(2.6, 7.5, pow((big - 0.80) * 5.0, 2.0))
			var tumble := rng.randf() * TAU + t * rng.randf_range(-0.25, 0.25)
			var hit := false
			for n in 2:
				hit = hit or p.distance_to(planet_pos(n) + Vector2(0, 24)) < RADII[n] + 40.0       # (not over a planet's name)
			if hit:
				continue
			draw_set_transform_matrix(base_xf * Transform2D(tumble, Vector2.ONE * rs / 48.0, 0.0, p))
			draw_texture(Icons.tex("rock"), Vector2(-48, -48), Color(0.5 + l * 0.6, 0.5 + l * 0.55, 0.5 + l * 0.5))
			draw_set_transform_matrix(base_xf)
		else:
			draw_circle(p, rng.randf_range(0.5, 1.5), Color(0.72 * l, 0.64 * l, 0.55 * l, 0.9))
	_draw_comet()
	# the road to the Sun: a line of light as far as you have come, points beyond
	for n in Game.SUN:
		var a := planet_pos(n)
		var b := planet_pos(n + 1)
		var dir := (b - a).normalized()
		a += dir * (RADII[n] + 14.0)
		b -= dir * (RADII[n + 1] + 14.0)
		if n < Game.conquered:
			draw_line(a, b, Color(UI.GOLD, 0.16), 6.0, true)
			draw_line(a, b, Color(1.0, 0.85, 0.6, 0.85), 1.6, true)
			var q := a.lerp(b, fposmod(t * 0.16 + n * 0.37, 1.0))
			for gl in 5:
				draw_circle(q, 7.0 - gl * 1.35, Color(1.0, 0.86, 0.6, 0.10 + 0.05 * gl))
			draw_circle(q, 1.7, Color(1.0, 0.97, 0.9))
		else:
			var steps := int(a.distance_to(b) / 11.0)
			var lead := fposmod(t * 0.35, 1.0)
			for k in steps:
				var on := n == Game.conquered
				var f := float(k) / steps
				var hit := exp(-pow((f - lead) * 9.0, 2.0)) if on else 0.0
				draw_circle(a.lerp(b, f), 1.1 + hit, Color(1.0, 0.85, 0.6, 0.30 + 0.7 * hit) if on else Color(1, 1, 1, 0.13))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## (Dec 24) The old star chart under everything: a net of fine lines around the Sun, degrees in its
## rim, a few constellations joined by dots - printed in the ink of an atlas of the eighties
var _chart_pts: Array = []
func _chart() -> void:
	var ink := Color(0.90, 0.84, 0.70)
	var a_ui := clampf(2.0 - cam_z, 0.0, 1.0)
	if a_ui <= 0.0:
		return
	var f := UI.narrow_font()
	for r: float in [250.0, 430.0, 610.0, 790.0]:
		draw_arc(SUN_C, r, 0.0, PI, 90, Color(ink, 0.07 * a_ui), 1.0, true)
	for i in 25:
		var d := Vector2.from_angle(PI * i / 24.0)
		draw_line(SUN_C + d * 130.0, SUN_C + d * 1000.0, Color(ink, (0.085 if i % 6 == 0 else 0.045) * a_ui), 1.0, true)
	for i in 145:
		var d := Vector2.from_angle(PI * i / 144.0)
		draw_line(SUN_C + d * 610.0, SUN_C + d * (622.0 if i % 6 == 0 else 616.0), Color(ink, 0.20 * a_ui), 1.0, true)
	for i in range(1, 24):
		var a := PI * i / 24.0
		draw_set_transform_matrix(Transform2D(cam_roll, Vector2(cam_z, cam_z), 0.0, SCREEN_C - (cam_c * cam_z).rotated(cam_roll)) * Transform2D(a - PI * 0.5, SUN_C + Vector2.from_angle(a) * 634.0))
		draw_string(f, Vector2(-20, 0), "%d°" % int(i * 7.5 + 90.0), HORIZONTAL_ALIGNMENT_CENTER, 40, 11, Color(ink, 0.30 * a_ui))
	draw_set_transform_matrix(Transform2D(cam_roll, Vector2(cam_z, cam_z), 0.0, SCREEN_C - (cam_c * cam_z).rotated(cam_roll)))
	if _chart_pts.is_empty():
		_chart_pts = [
			["МЕДВЕЖОНОК", [Vector2(92, 214), Vector2(128, 262), Vector2(118, 318), Vector2(172, 342), Vector2(228, 322), Vector2(214, 268), Vector2(128, 262)]],
			["ЛЯГУШКА", [Vector2(236, 604), Vector2(180, 580), Vector2(150, 620), Vector2(206, 650), Vector2(262, 646), Vector2(236, 604)]],
			["ЕДИНОРОГ", [Vector2(880, 92), Vector2(930, 142), Vector2(980, 128), Vector2(1012, 176), Vector2(988, 226), Vector2(930, 142)]],
			["ЯКОРЬ", [Vector2(1010, 620), Vector2(1046, 664), Vector2(1100, 672), Vector2(1140, 640), Vector2(1046, 664), Vector2(1062, 604)]]]
	for c: Array in _chart_pts:
		var ps: Array = c[1]
		for i in ps.size() - 1:
			draw_dashed_line(ps[i], ps[i + 1], Color(ink, 0.17 * a_ui), 1.0, 4.0, true, true)
		for i in ps.size():
			var s := 3.4 if i % 3 == 0 else 2.3
			var p: Vector2 = ps[i]
			draw_circle(p, s + 2.4, Color(0.06, 0.06, 0.06, 0.6 * a_ui))
			for q in 4:
				var u := Vector2.from_angle(PI * 0.25 * q)
				draw_line(p - u * s, p + u * s, Color(ink, 0.62 * a_ui), 1.0, true)
		var mid: Vector2 = ps[0]
		draw_string(f, mid + Vector2(-60, -12), str(c[0]), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(ink, 0.34 * a_ui))


## Every now and then a comet falls past the Sun: its two tails always point away from it
func _draw_comet() -> void:
	var k := fposmod(t + 6.0, 38.0) / 15.0
	if k > 1.0:
		return
	var way := int((t + 6.0) / 38.0)
	var a := lerpf(-2.6, 2.6, k) + 0.4
	var ax := Vector2(470.0, 210.0 + (way % 3) * 45.0)
	var tilt := -0.5 + (way % 4) * 0.36
	var p := SUN_C + (Vector2(sin(a) * ax.x, cos(a) * ax.y + ax.y * 0.55)).rotated(tilt)
	var out := (p - SUN_C).normalized()
	var near := clampf(1.0 - (p - SUN_C).length() / 620.0, 0.15, 1.0)
	var l := 60.0 + 190.0 * near
	var side := Vector2(-out.y, out.x)
	var al := smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.92, 1.0, k))
	for q: Array in [[out, 1.0, Color(0.80, 0.88, 0.88, 0.30)], [(out - side * 0.22).normalized(), 0.72, Color(1.0, 0.90, 0.72, 0.30)]]:
		var d: Vector2 = q[0]
		var n := Vector2(-d.y, d.x)
		var c: Color = q[2]
		c.a *= al
		var tip := p + d * l * float(q[1])
		for w: float in [1.0, 0.45]:
			draw_primitive(PackedVector2Array([p - n * 2.6 * w, p + n * 2.6 * w, tip + n * 13.0 * w]), PackedColorArray([c, c, Color(c, 0.0)]), PackedVector2Array())
			draw_primitive(PackedVector2Array([p - n * 2.6 * w, tip + n * 13.0 * w, tip - n * 13.0 * w]), PackedColorArray([c, Color(c, 0.0), Color(c, 0.0)]), PackedVector2Array())
	for i in 4:
		draw_circle(p, 6.5 - i * 1.6, Color(0.80, 0.93, 1.0, (0.10 + 0.22 * i) * al), true, -1.0, true)


## Above the globes: rings, names, the ship
func _draw_marks() -> void:
	if ship_state == "ship":
		return
	var m := marks
	m.draw_set_transform(SCREEN_C - (cam_c * cam_z).rotated(cam_roll), cam_roll, Vector2(cam_z, cam_z))
	var head := UI.head_font()
	var a_ui := clampf(2.0 - cam_z, 0.0, 1.0)
	for n in Game.PLANETS.size():
		var p := planet_pos(n)
		var r: float = RADII[n] * 1.12
		var pl: Dictionary = Game.PLANETS[n]
		var status := _status(n)
		if n == selected and n != Game.SUN:
			# four corners of a target around the chosen planet
			for q in 4:
				var b := q * PI * 0.5 + PI * 0.25
				m.draw_arc(p, r + 11.0, b - 0.32, b + 0.32, 14, Color(1, 1, 1, 0.95 * a_ui), 2.0, true)
		elif n == hovered:
			m.draw_arc(p, r + 9.0, 0, TAU, 64, Color(1, 1, 1, 0.45 * a_ui), 1.2, true)
		if status == "next" and n != Game.SUN:
			var pu := fposmod(t * 0.55, 1.0)
			m.draw_arc(p, r + 5.0 + pu * 20.0, 0, TAU, 64, Color(UI.GOLD, (1.0 - pu) * 0.8 * a_ui), 2.0, true)
		var ly := p.y + r + 22.0
		var tc := Color(UI.TEXT, a_ui) if status != "locked" else Color(UI.SOFT, 0.75 * a_ui)
		m.draw_string_outline(head, Vector2(p.x - 90, ly), pl["name"], HORIZONTAL_ALIGNMENT_CENTER, 180, 18, 6, Color(0, 0, 0, 0.55 * a_ui))
		m.draw_string(head, Vector2(p.x - 90, ly), pl["name"], HORIZONTAL_ALIGNMENT_CENTER, 180, 18, tc)
		var under := {"united": "Free", "next": "Held by the Umbra", "locked": ""}[status] as String
		if n == 0:
			under = "Home"
		if under != "":
			m.draw_string(UI.font(), Vector2(p.x - 90, ly + 16), under, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, Color(UI.GREEN if status == "united" else UI.GOLD, 0.9 * a_ui))
	m.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_ship()
	_draw_flight_streaks()
	if dim > 0.0:
		m.draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.018, 0.015, dim))


func _status(n: int) -> String:
	if n == 0 or n <= Game.conquered:
		return "united"
	if n == Game.conquered + 1:
		return "next"
	return "locked"


## Shard mine equipment for a freed planet: buy the kit on the ship, then build it on the planet
func _mine_box(n: int) -> void:
	var pid: String = Game.PLANETS[n]["id"]
	if not Game.mine_of(pid).is_empty():
		return
	if int(Game.mine_kits.get(pid, 0)) > 0:
		# unused equipment: back to the ship, shards refunded (buy it again any time)
		var rb := UI.button("Send equipment back  ·  +%d shards" % Game.mine_kit_price(n), UI.GREY.lightened(0.3), Vector2(296, 38), 14)
		rb.pressed.connect(func():
			if Game.return_kit(n):
				_show_info(n))
		info_box.add_child(rb)
		return
	var why := Game.can_buy_kit(n)
	var kb := UI.button("Mine equipment  ·  %d shards" % Game.mine_kit_price(n), UI.SHARD, Vector2(296, 42), 15)
	kb.disabled = why != ""
	kb.pressed.connect(func():
		if Game.buy_kit(n):
			_show_info(n))
	info_box.add_child(kb)


func _tame(n: Node) -> void:
	if not is_instance_valid(n):
		return
	if n is Label and n.get_parent() == info_box:
		var l := n as Label
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 0.0
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elif n is Button:
		var b := n as Button
		b.custom_minimum_size.x = minf(b.custom_minimum_size.x, 296.0)
		b.clip_text = true
	for c in n.get_children():
		_tame(c)


## What one needs there: how many elements the Umbra wear, whose veils they have, and what you have
func _what_waits(n: int) -> void:
	var top := int(Game.UMBRA_ELS[n])
	var l: Array = Game.units.map(func(u: Dictionary) -> int: return Game.elements(u))
	l.sort()
	l.reverse()
	l = l.slice(0, Game.MAX_PLACES)
	var sum := 0.0
	for e2: int in l:
		sum += e2
	var mine := sum / maxf(1.0, l.size())
	var ok := mine >= top - 0.45
	info_box.add_child(UI.label("The Umbra wear %d element%s" % [top, "" if top == 1 else "s"], 14, UI.TEXT))
	info_box.add_child(UI.label("Your best five: %.1f on average" % mine, 14, UI.GREEN if ok else UI.ORANGE))
	var need := {}
	for s in range(1, Game.WIN_ROUNDS + 1):
		for v: String in Game.wave_veils(n, s):
			need[v] = true
	if need.is_empty():
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	info_box.add_child(row)
	row.add_child(UI.label("Veils", 14, UI.SOFT))
	for v2: String in need:
		var have := Game.units.any(func(u: Dictionary) -> bool: return (u["species"] as Array).has(v2))
		var ic := UI.strength_icon(str(Game.planet(Game.planet_index(v2))["strength"]), 24.0)
		ic.tooltip_text = "%s tears this veil%s" % [Game.planet(Game.planet_index(v2))["name"], "" if have else " - you have no such creature yet"]
		ic.modulate = Color.WHITE if have else Color(1.0, 0.45, 0.35, 0.75)
		row.add_child(ic)
	row.add_child(UI.info_button("The veils", BattleScreen.VEILS, UI.RED.lightened(0.2)))


func _show_info(n: int) -> void:
	_light_planets()
	for c in info_box.get_children():
		c.queue_free()
	var pl: Dictionary = Game.PLANETS[n]
	var pid := str(pl["id"])
	if Game.can_explore(n):
		ArtList.fetch(pid)
	var status := _status(n)
	var st: Dictionary = Game.STRENGTHS[pl["strength"]]
	var acc := Color(pl["accent"]).lerp(UI.TEXT, 0.3)
	# who holds it, the name, and an (i) with everything to read about the planet
	var chip := {"united": ["Free world" if n > 0 else "Your home", UI.GREEN], "next": ["Held by the Umbra", UI.GOLD], "locked": ["Held by the Umbra  ·  out of reach", UI.SOFT]}
	info_box.add_child(UI.caption(str(chip[status][0]), chip[status][1]))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	info_box.add_child(head)
	var nm := UI.label(pl["name"], 32, acc)
	nm.add_theme_font_override("font", UI.bold_font())
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nm)
	var more := "%s.\n\n%s\n\nCreature: %s  ·  %s\nWhat its animals can do: %s - %s" % [pl["kind"], pl["desc"], pl["species"], pl["tool"], st["name"], st["desc"]]
	match status:
		"united":
			more += "\n\nFree! Land on it and catch its animals with bio-orbs; at the capsule 3 of them become a fighting creature.\n\nShard mine: buy the mine equipment here, land and carry the crate to a good place - the planet's dangers decide where a mine survives. It makes %s until it is full." % Game.mine_rate_text(n)
			if n == Game.conquered:
				more += "\n\nYour ship is here (front line)."
		"next":
			more += "\n\nThe Umbra hold %s and use the %s of its animals. The battle has several combats: win %d before you lose %d.\n\nFree it first - then you can land, catch its animals and fuse creatures with its element." % [pl["name"], st["name"], Game.WIN_ROUNDS, Game.LIVES]
		"locked":
			more += "\n\nFree %s first." % Game.PLANETS[Game.conquered + 1]["name"]
	head.add_child(UI.info_button(pl["name"], more, acc))
	info_box.add_child(UI.label(str(pl["kind"]), 14, UI.SOFT))
	info_box.add_child(HSeparator.new())
	info_box.add_child(UI.strength_line(pl["strength"], 30.0, 240.0))
	# the numbers that matter, side by side
	var crew := 0
	for u in Game.units:
		if (u["species"] as Array).has(pid):
			crew += 1
	var known := Biomes.ALL.has(pid)
	if known and status == "united":
		info_box.add_child(HSeparator.new())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		info_box.add_child(row)
		var gp: Array = Game.guide_progress(pid)
		row.add_child(UI.stat("%d/%d" % [gp[0], gp[1]], "species"))
		row.add_child(UI.stat(str(Game.sample_count(pid)), "in the lab"))
		row.add_child(UI.stat(str(crew), "in crew"))
		if Game.can_develop(n):
			var m: Array = Game.mine_of(pid)
			var ms := "no mine"
			if not m.is_empty():
				ms = "mine wrecked" if (m[1] as Dictionary).get("damaged", false) else "mine  %d / %d shards" % [Game.mine_stock(pid), Game.mine_cap(n)]
			elif int(Game.mine_kits.get(pid, 0)) > 0:
				ms = "mine equipment on board"
			if ms != "no mine":
				info_box.add_child(UI.label(ms.capitalize() if ms != "" else "", 14, UI.SHARD))
	elif status == "next":
		info_box.add_child(UI.label("Win %d combats  ·  you have %d lives" % [Game.WIN_ROUNDS, Game.LIVES], 15, UI.TEXT))
		_what_waits(n)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 2)
	info_box.add_child(gap)
	# one main thing to do, then the quiet rest
	match status:
		"united":
			if Game.can_develop(n):
				var vb := UI.primary("Land on %s" % pl["name"], UI.GOLD, Vector2(296, 52), 19)
				vb.pressed.connect(func(): main.show_planet(n))
				info_box.add_child(vb)
				if n == 0:
					var tb := UI.button("Training ground", UI.ORANGE, Vector2(296, 42), 16)
					tb.tooltip_text = "Learn to fight: nothing can be lost here"
					tb.pressed.connect(func(): main.show_training())
					info_box.add_child(tb)
				_mine_box(n)
			if n > 0:
				var fb := UI.button("Fight here again", UI.ORANGE, Vector2(296, 38), 15)
				fb.tooltip_text = "The battle for %s once more: nothing can be lost, a few coins to win" % pl["name"]
				fb.pressed.connect(func(): main.show_battle(n))
				info_box.add_child(fb)
		"next":
			var b := UI.primary("Free %s" % pl["name"], UI.GOLD, Vector2(296, 52), 19)
			b.pressed.connect(func(): main.show_battle(n))
			info_box.add_child(b)
	if known:
		var two := HBoxContainer.new()
		two.add_theme_constant_override("separation", 8)
		info_box.add_child(two)
		var gb := UI.button("Fusion lab", UI.PINK, Vector2(144, 42), 15)
		gb.pressed.connect(func():
			var lab := GenmodLab.open(self, pid, func(_u: Dictionary): pass)
			lab.tree_exited.connect(func():
				if is_inside_tree() and not is_queued_for_deletion():
					_show_info(n)))
		two.add_child(gb)
		var fgb := UI.button("Field guide" + (" *" if Game.legend_unlocked(pid) else ""), UI.GREEN, Vector2(144, 42), 15)
		fgb.pressed.connect(func(): FieldGuide.open(self, pid))
		two.add_child(fgb)
