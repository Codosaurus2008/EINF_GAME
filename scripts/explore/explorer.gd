class_name Explorer
extends Node3D
## The player on foot on a round planet. Gravity always pulls towards the planet's centre, so
## you can walk all the way around it; "up" is away from the centre wherever you are.
##   WASD walk, Shift run, Space jump, mouse / touchpad or arrow keys look around.
## In the sea (Aquora): you walk in from the beach, start swimming when it gets deep,
## W swims where you look (also down = diving), Space rises, Shift (or C) sinks, Ctrl swims
## faster. Lakes are deep enough to swim as well; streams and small pools are only for wading.
## Steep walls can't be walked up. Mushroom caps (world.platforms) can be stood on and
## some of them throw you up high.
## The explorer has a visible body (suit, helmet, backpack) with walk / run / jump / swim
## animations; in first person the head is hidden.

## Sizes are final values (not multipliers): the explorer is about 90 cm tall (was 60 cm) -
## body, eyes, collision radius, speeds, swimming depths and the cameras all match that size
## (Dec 16: the explorer is 1.4 x bigger - about 1.26 m - on smaller planets; all body
## sizes, depths and speeds below follow SIZE)
const SIZE := 1.4
const MODEL_SCALE := 0.975 * SIZE  # the body model is built 0.92 m tall
const WALK := 3.0               # (Dec 2026: a calmer pace on the smaller planets; was 3.9)
const RUN := 6.0
const SNEAK := 1.45             # (Dec 24) Ctrl: bent knees, quiet - shy animals let you come twice as close
const JUMP := 7.2               # same push on every planet: low gravity = higher, longer jumps
const FALL_K := 1.35            # you come down a bit faster than you go up (snappy, not floaty)
const STEP_UP := 0.3 * SIZE            # a ledge this much above your feet can be stepped / jumped onto
## In the air you keep (and can build) more speed: a running jump covers about 7 m and reaches
## about 1.5 m high at normal gravity
const AIR_BOOST := 1.4
const EYE := 0.86 * SIZE               # (first person: eyes at the top of the helmet)
const HEIGHT := 0.9 * SIZE
const BODY_R := 0.22 * SIZE
const KEY_TURN := 2.2
const SWIM := 2.9
const SWIM_FAST := 4.8
const MAX_RISE := 1.35          # steepest slope you can walk up (height per metre)
const SWIM_DEPTH := 0.63 * SIZE        # water deeper than this: you float and swim
## (Dec 2026) on foot you can't go into water deeper than this - only riding an animal that swims
## (capybara, goose ...) gets you across
const WADE_MAX := 0.5 * SIZE
var too_deep_t := 0.0           # > 0: you just tried to wade in too deep (the screen shows a hint)
const SEABED_MAX := 7.0         # down to this depth you can stand and walk on the sea floor
const FLOAT := 0.22 * SIZE             # body centre this far under the surface when floating

var world: SphereWorld
var capsule: Node3D             # the parked capsule (you can't walk through it)
var heading := Vector3.FORWARD  # where you face, along the ground
var pitch := 0.0
var vel := Vector3.ZERO         # along the ground (swimming: in any direction)
## (Dec 21) fall damage: landing faster than a normal jump hurts (the explore screen keeps your health)
signal jumped
signal touched(speed: float)      # back on the ground
signal hurt(amount: float)
const SAFE_LAND := 10.0          # m/s - a normal jump lands at ~8.5
const HURT_PER := 9.0            # health lost per m/s above that (100 = dead: ~21 m/s, a fall of ~16 m)
var fall := 0.0                 # speed away from (+) / towards (-) the centre
var on_ground := true
var jump_buf := 0.0
var sneaking := false
var sneak_k := 0.0
var swimming := false          # floating / swimming (at the surface or under water)
var current := Vector3.ZERO     # push of a stream's current while wading
var water_state := "land"       # land, swim, seabed
var controls := true
var sensitivity := 0.003
var bob_t := 0.0
var bob := 0.0
var ripple_t := 0.0
var dust_t := 0.0
var bubble_t := 0.0
var platform := -1              # index of the mushroom cap you stand on (-1 = none)
var first_person := false
var carrying := false           # holding an animal in both hands (arms forward)

# body
var rig: Node3D
var suit: Suit
var look_d := Vector2.ZERO        # how far you turned the view since the last frame (the hands lag behind)
var seated := false               # sitting on a ridden animal (legs astride, hands forward)
var gait := 0.0
var swim_k := 0.0               # 0 = upright .. 1 = lying in the water
var air_t := 0.0


func _ready() -> void:
	_build_body()


func up() -> Vector3:
	return position.normalized()


func right() -> Vector3:
	return heading.cross(up()).normalized()


func look_dir() -> Vector3:
	return heading.rotated(right(), pitch)


func eye() -> Vector3:
	return position + up() * (lerpf(EYE, FLOAT + 0.13, swim_k) + bob - sneak_k * 0.3)


func speed() -> float:
	return vel.length()


## Under the water surface (head included)?
func underwater() -> bool:
	return water_state != "land" and eye().length() < world.water_top(position) - 0.03


## Depth of the sea or lake at p (0 = no swimmable water / dry land)
func sea_depth(p: Vector3) -> float:
	return world.swim_depth(p)


## Out of the capsule or off an animal: onto the ground - or, where the water is deep, into it at the
## surface (Dec 26: not down onto the bottom)
func set_down(p: Vector3, h: Vector3) -> void:
	place(p, h)
	if world.swim_depth(p) > SWIM_DEPTH:
		position = p.normalized() * (world.water_top(p) - FLOAT)
		water_state = "swim"


func place(p: Vector3, face: Vector3) -> void:
	var u := p.normalized()
	position = u * world.walk_radius(p)
	heading = (face - u * face.dot(u)).normalized()
	if heading.length() < 0.5:
		heading = SphereTerrain.surface_basis(u, 0.0).z
	pitch = 0.0
	vel = Vector3.ZERO
	fall = 0.0
	on_ground = true
	swimming = false
	water_state = "land"


var zoom := 1.0                  # how many times larger you see (ExploreScreen._zoom)


func look(rel: Vector2) -> void:
	rel /= zoom                       # (zoomed in the same hand movement turns you less)
	heading = heading.rotated(up(), -rel.x * sensitivity)
	look_d += rel * sensitivity
	pitch = clampf(pitch - rel.y * sensitivity, -1.45, 1.45)


func set_first_person(on: bool) -> void:
	if on == first_person and suit and suit.first == on:
		return
	first_person = on
	if suit:
		# the body stays as a shadow on the ground; its own arms are drawn in front of the camera
		suit.set_first(on)


## Sitting on a ridden animal (called every frame while riding - the explorer's own animation
## is paused then): thighs forward and astride, knees bent down along the animal's sides,
## hands forward holding on. The explorer's origin is lowered so the hips sit on the back
## (see SEAT_DROP).
const SEAT_DROP := 0.40 * MODEL_SCALE   # hips above the feet when standing
var ride_lean := 0.0

func sit_pose(delta: float, width := 0.3) -> void:
	if rig == null:
		return
	seated = true
	rig.rotation = Vector3.ZERO
	rig.position = Vector3.ZERO
	suit.want_hold = carrying
	suit.seat_w = width
	suit.animate(self, delta)


## Back on the feet: legs straight again
func stand_up() -> void:
	seated = false


## The right hand (world position): where a carried thing is held
func hand_r_point() -> Vector3:
	if suit == null:
		return position + up() * HEIGHT * 0.5 + right() * 0.35 + heading * 0.2
	return suit.hand_point()


## In front of the chest (world position): where a carried crate rests
func hands_point() -> Vector3:
	return position + up() * HEIGHT * 0.6 + heading * 0.3


func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


## Water deep enough here to swim (the sea of Aquora)?
func _deep_water(p: Vector3) -> bool:
	return world.swim_depth(p) > SWIM_DEPTH


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("explorer", _pt)


func _update_frame(delta: float) -> void:
	if not visible:
		return
	delta = minf(delta, 0.05)
	var u := up()
	heading = (heading - u * heading.dot(u)).normalized()
	var fwd := 0.0
	var side := 0.0
	var run := false
	var jump := false
	var sink := false
	sneaking = false
	if controls:
		fwd = _key(KEY_W) - _key(KEY_S)
		side = _key(KEY_D) - _key(KEY_A)
		jump = Input.is_physical_key_pressed(KEY_SPACE)
		if water_state == "land":
			run = Input.is_physical_key_pressed(KEY_SHIFT)
			sink = Input.is_physical_key_pressed(KEY_C)
			sneaking = (Input.is_physical_key_pressed(KEY_CTRL) or sink) and on_ground
		else:
			# in the water: Space rises, Shift (or C) sinks, Ctrl swims faster
			run = Input.is_physical_key_pressed(KEY_CTRL)
			sink = Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_C)
		var turn := _key(KEY_RIGHT) - _key(KEY_LEFT)
		var tilt := _key(KEY_UP) - _key(KEY_DOWN)
		if turn != 0.0 or tilt != 0.0:
			look(Vector2(turn, -tilt) * KEY_TURN * delta / sensitivity)
	# land -> swim (water reaches the chest) -> seabed (sink to a shallow floor) -> swim / land
	var depth := sea_depth(position)
	var wr := world.swim_surface(position)
	var in_flood := world.tide_on and absf(wr - world.tide_r()) < 0.01      # (the flood lifts you, you never stand under it)
	match water_state:
		"land":
			if depth > SWIM_DEPTH and wr > -INF and position.length() < wr + 0.38:
				water_state = "swim"
				# jumping in: the faster you come down, the bigger the splash; running in throws
				# spray forwards
				world.splash(position.normalized() * wr, 0.12 + absf(fall) * 0.08 + vel.length() * 0.02)
				if vel.length() > 1.2:
					Effects.spray(world, position.normalized() * wr, position.normalized(), vel.normalized(), 0.2 + vel.length() * 0.08)
				vel *= 0.5
				fall = minf(fall, 0.0) * 0.3
		"swim":
			if depth <= SWIM_DEPTH:
				water_state = "land"
				position = position.normalized() * world.walk_radius(position)
				fall = 0.0
				on_ground = true
			elif depth <= SEABED_MAX and position.length() < world.walk_radius(position) + 0.38 and (sink or (not in_flood and vel.length() < 0.4 and fall < 0.2)):
				water_state = "seabed"
				on_ground = true
				fall = 0.0
		"seabed":
			if depth <= SWIM_DEPTH:
				water_state = "land"
			elif depth > SEABED_MAX or (jump and on_ground) or (in_flood and not sink):
				water_state = "swim"
				fall = 1.6 if jump else 0.3
				on_ground = false
	swimming = water_state == "swim"
	if swimming:
		_swim(delta, fwd, side, run, jump, sink)
	elif water_state == "seabed":
		_walk(delta, fwd, side, run, false, 0.5, 0.3)
	else:
		_walk(delta, fwd, side, run, jump, 1.0, 1.0)
	# flood water: the current drags you along (wading or swimming) - get out to high ground
	if world.flood and world.flood.busy():
		var fd := world.flood.depth_at(position)
		if fd > 0.05:
			var fl := world.flood.flow_at(position)
			var drag := clampf(fd * 1.4, 0.15, 0.9)
			position = _push_out(position + fl * delta * drag)
			if not swimming:
				position = position.normalized() * world.walk_radius(position)
	var nu := up()
	heading = (heading - nu * heading.dot(nu)).normalized()
	basis = Basis(nu.cross(heading).normalized(), nu, heading)
	_animate(delta)


## The wind's push along the ground here (m/s): nothing in a breeze, strong in a storm, in
## gusts that come and go; the hills shelter you a little
var _gust_t := 0.0
var wind_lean := Vector2.ZERO     # how hard you lean into the wind: forward, to the right (-1 .. 1)
func wind_push() -> Vector3:
	if world == null or world.weather == null:
		return Vector3.ZERO
	var w := float(world.weather.wind)
	if w < 0.6:
		return Vector3.ZERO
	_gust_t += get_process_delta_time()
	var gust := 0.65 + 0.25 * sin(_gust_t * 0.55) + 0.15 * sin(_gust_t * 1.7 + 1.3)
	var u := up()
	var wd: Vector3 = world.weather.wind_dir
	wd -= u * wd.dot(u)
	if wd.length() < 0.01:
		return Vector3.ZERO
	return wd.normalized() * (w - 0.5) * 1.2 * gust * world.in_storm(position + u * 0.6)      # (down in the hollow the air is still)


# ================================================================== on land
func _walk(delta: float, fwd: float, side: float, run: bool, jump: bool, speed_k: float, grav_k: float) -> void:
	var u := up()
	var wish := heading * fwd + right() * side
	if wish.length() > 1.0:
		wish = wish.normalized()
	wish *= (SNEAK if sneaking else (RUN if run else WALK)) * speed_k
	sneak_k = move_toward(sneak_k, 1.0 if sneaking else 0.0, delta * 5.0)
	# (Dec 18) the wind: walking into a storm is slow and hard, with it a little easier; strong
	# gusts push you along (more in the air - a jump in a storm carries you sideways)
	var wf := wind_push()
	# (Dec 26) and it only works on you while you MOVE: when you stand you have a firm footing. Walking
	# into it you lean forward with your whole upper body (Suit._walk), walking across it you lean into it
	var walk_k := smoothstep(0.1, 1.2, wish.length())
	if wf.length() > 0.01 and walk_k > 0.0:
		var against := -wish.normalized().dot(wf.normalized())
		var k := wf.length()
		wish *= 1.0 - clampf(against, 0.0, 1.0) * clampf(k * 0.4, 0.0, 0.6) + clampf(-against, 0.0, 1.0) * k * 0.08
		wish += wf * (0.35 if on_ground else 0.9) * walk_k
	var gale := clampf(wf.length() / 1.8, 0.0, 1.0) * (1.0 if on_ground else 0.4)
	var into := Vector2.ZERO
	if gale > 0.02:
		var wn := -wf.normalized()
		into = Vector2(wn.dot(heading), wn.dot(right())) * gale * lerpf(0.22, 1.0, smoothstep(0.1, 1.0, vel.length()))
	wind_lean = wind_lean.lerp(into, minf(1.0, delta * 3.0))
	# smooth start and stop; in the air you can still steer (aim for the next mushroom) and you
	# carry more speed (long jumps)
	if not on_ground:
		wish *= AIR_BOOST
	vel -= u * vel.dot(u)
	var accel := (22.0 if on_ground else 7.5) * (0.5 if grav_k < 1.0 else 1.0)
	vel = vel.move_toward(wish, accel * delta)
	# (Dec 26: a press that comes a moment before your feet touch, or just after they left an edge, counts too -
	# over bumps, above all in low gravity, Space often did nothing)
	jump_buf = 0.16 if jump else maxf(jump_buf - delta, 0.0)
	if jump_buf > 0.0 and (on_ground or (air_t < 0.12 and fall <= 0.4)):
		jump_buf = 0.0
		fall = JUMP * (0.75 if grav_k < 1.0 else 1.0)
		on_ground = false
		platform = -1
		# a running jump throws you forward
		vel *= AIR_BOOST if vel.length() > 0.5 else 1.0
		world.make_noise(position, 0.6)
		jumped.emit()
		if sea_depth(position) > 0.0 or world.terrain.water_surface(u) > -INF:
			world.splash(position, 0.08)
	fall -= world.gravity * grav_k * delta * (FALL_K if fall < 0.0 else 1.0)
	# landing help: coming down over (or just beside) a mushroom cap, you drift gently towards
	# its middle - jumps onto caps land instead of sliding off the edge
	if not on_ground and fall < 0.0:
		var feet_r := position.length()
		for pf: Dictionary in world.platforms:
			var top_p: Vector3 = pf["pos"]
			var dd := top_p - position
			var flat := dd - u * dd.dot(u)
			var below := feet_r - top_p.length()
			if below > -0.2 and below < 4.0 and flat.length() < float(pf["r"]) * 1.7:
				vel += flat.normalized() * minf(flat.length(), 1.0) * 6.0 * delta
				break
	# move in small steps (fast falls, mushroom bounces and running can't skip through a thin
	# cap, a rock outline or a wall)
	var steps := clampi(int(ceil(maxf(vel.length(), absf(fall)) * delta / 0.06)), 1, 10)
	var dt := delta / steps
	# the current of a stream or river pushes you gently downstream while you wade
	var flow := world.terrain.river_flow(u)
	if flow != Vector3.ZERO and on_ground:
		var wade := clampf((world.terrain.river_surface(u) - world.terrain.height(u)) / 0.3, 0.0, 1.0)
		vel += flow * wade * 2.2 * delta
		current = flow * wade
	else:
		current = Vector3.ZERO
	for si in steps:
		if _step(dt, jump):
			return
	_after_walk(delta)


## One small movement step on land. Returns true when a mushroom threw you up again.
func _step(dt: float, jump: bool) -> bool:
	var feet := position.length()
	var nxt := position + (vel + current * 0.55) * dt
	# lava stops you
	var low := feet < world.walk_radius(position) + 0.5       # (not up on a rock or a floating island)
	if low and world.walk_blocked(nxt) and sea_depth(nxt) <= 0.0:
		nxt = position
		vel = Vector3.ZERO
	# deep water stops you too (wading only up to the hips; a flood can still sweep you in)
	if water_state == "land":
		var dn := sea_depth(nxt)
		if dn > WADE_MAX and dn > sea_depth(position) + 0.001:
			nxt = position
			vel *= 0.2
			too_deep_t = 0.6
	nxt = _push_out(nxt)
	# walls: steep ground ahead that is higher than your feet can't be walked or jumped into
	# (before, a jump into a cliff put you on top of it)
	if platform < 0:
		var step := (nxt - position).length()
		if step > 0.00001:
			var g_here := world.walk_radius(position)
			var g_next := world.walk_radius(nxt)
			var too_steep := (g_next - g_here) > step * MAX_RISE and (low or g_next > feet + STEP_UP)
			if on_ground and too_steep:
				nxt = position
				vel *= 0.2
			elif not on_ground and g_next > feet + (0.0 if fall > 0.6 else STEP_UP) and too_steep:
				# in the air against a wall: slide along it, don't climb through it
				var n := (nxt - position).normalized()
				vel -= n * maxf(vel.dot(n), 0.0)
				nxt = position
	nxt += nxt.normalized() * fall * dt
	# floating islands: solid from every side, free to walk under
	if world.isles:
		var ko := world.isles.keep_out(position, nxt, HEIGHT, BODY_R, STEP_UP)
		nxt = ko[0]
		if ko[1]:
			fall = minf(fall, 0.0)
	# stand on the curved ground (exactly as it is drawn) or on a mushroom cap
	var g := world.walk_radius(nxt)
	# rocks and cliffs can be climbed: their tops carry you
	var rock := world.top_under(nxt, position.length(), STEP_UP)
	if rock > g:
		g = rock
	if world.isles:
		var isle := world.isles.floor_r(nxt, position.length(), STEP_UP)
		if isle > g:
			g = isle
	var pl := _platform_under(nxt)
	if pl >= 0:
		var top_p: Vector3 = world.platforms[pl]["pos"]
		var top := top_p.length()
		if top > g:
			g = top
	var r := nxt.length()
	if r <= g and not on_ground and fall > 0.6:
		# (Dec 26: jumping while you run uphill: the ground rose faster than you did, and the jump was over in
		# the same moment it began. Now the slope lifts you along and you go on rising)
		position = nxt.normalized() * (g + 0.005)
		return false
	if r <= g:
		nxt = nxt.normalized() * g
		var landing_speed := -fall
		fall = 0.0
		if not on_ground and landing_speed > 3.0:
			world.make_noise(nxt, clampf(landing_speed * 0.15, 0.3, 1.5))
		var bouncy := pl >= 0 and float(world.platforms[pl]["bounce"]) > 0.0
		if not on_ground and landing_speed > SAFE_LAND and not bouncy and sea_depth(nxt) < 0.4:
			hurt.emit((landing_speed - SAFE_LAND) * HURT_PER)
		if not on_ground and landing_speed > 1.0 and (sea_depth(nxt) > 0.0 or world.terrain.water_surface(nxt.normalized()) > -INF):
			world.splash(nxt, 0.05 + landing_speed * 0.03)
		if not on_ground and pl >= 0 and absf(r - g) < 0.6:
			platform = pl
			var bounce := float(world.platforms[pl]["bounce"])
			if bounce > 0.0 and landing_speed > 0.5:
				# the cap squashes and throws you up again (a little higher if you hold Space)
				fall = bounce * (1.12 if jump else 1.0)
				world.mushroom_bounce(pl, landing_speed)
				nxt = nxt.normalized() * (g + 0.02)
				on_ground = false
				position = nxt
				return true
		if not on_ground and landing_speed > 1.5:
			touched.emit(landing_speed)
		on_ground = true
		if pl < 0:
			platform = -1
	elif on_ground and fall <= 0.0 and r - g < 0.5 * HEIGHT:
		nxt = nxt.normalized() * g                # follow the ground downhill
		fall = 0.0
	else:
		on_ground = false
	position = nxt
	return false


func _after_walk(delta: float) -> void:
	# wading through shallow water makes rings
	var flat := vel.length()
	ripple_t -= delta
	if flat > 0.4 and ripple_t <= 0.0 and water_state == "land" and sea_depth(position) > 0.0:
		ripple_t = 0.3
		world.add_ripple(position, 0.08 + flat * 0.03, 0.25)
		if flat > 2.0:
			Effects.splash(world, position + up() * 0.02, up(), 0.04)
	# wading through a river, stream or pool: little splashes at your feet
	if flat > 0.4 and ripple_t <= 0.0 and world.terrain.water_surface(position.normalized()) > world.terrain.height(position.normalized()):
		ripple_t = 0.3
		Effects.splash(world, position + up() * 0.03, up(), 0.03 + flat * 0.01)
		world.add_ripple(position, 0.10 + flat * 0.03, 0.28)
	# running kicks up dust (sand, soil, ash) or snow at your feet
	if on_ground and flat > 3.0 and water_state == "land" and sea_depth(position) <= 0.0:
		dust_t -= delta
		if dust_t <= 0.0:
			dust_t = 0.28
			var dc: Color = world.terrain.zone_colors(position.normalized())[0]
			if world.pid == "glacia":
				dc = Color(0.95, 0.97, 1.0)
			Effects.dust(world, position + up() * 0.03, up(), dc.lightened(0.25), 0.3)
	if on_ground and flat > 0.4:
		bob_t += delta * flat * 4.5
		bob = sin(bob_t) * 0.005
	else:
		bob = lerpf(bob, 0.0, minf(1.0, delta * 8.0))


## The mushroom cap below p (or -1)
func _platform_under(p: Vector3) -> int:
	var u := p.normalized()
	var best := -1
	var best_top := -INF
	for i in world.platforms.size():
		var pf: Dictionary = world.platforms[i]
		var top: Vector3 = pf["pos"]
		var d := p - top
		var flat := (d - u * d.dot(u)).length()
		if flat > float(pf["r"]):
			continue
		var above := d.dot(u)
		# only when you come from above (not from under the cap)
		if above > -0.45 and above < 2.5 and top.length() > best_top:
			best_top = top.length()
			best = i
	return best


# ================================================================== in the sea
var _wr_was := 0.0               # where the water was in the last picture
func _swim(delta: float, fwd: float, side: float, run: bool, jump: bool, sink: bool) -> void:
	var u := up()
	var wr := world.swim_surface(position)
	if wr == -INF:
		water_state = "land"
		return
	var sp := SWIM_FAST if run else SWIM
	# swim where you look (looking down + W = diving), Space up, C down
	var wish := look_dir() * fwd + right() * side
	if wish.length() > 1.0:
		wish = wish.normalized()
	wish = wish * sp + u * ((1.0 if jump else 0.0) - (1.0 if sink else 0.0)) * sp * 0.8
	var v3 := vel + u * fall
	v3 = v3.move_toward(wish, 12.0 * delta)
	# water resistance: grows with speed (fast strokes are held back more than slow ones)
	v3 *= exp(-(0.3 + v3.length() * 0.12) * delta)
	# the surface moves with the waves: you rise and fall with them while floating
	var on_sea := absf(wr - world.water_radius()) < 0.01 or (world.tide_on and absf(wr - world.tide_r()) < 0.01)
	var surface_r := wr - FLOAT + (world.wave_at(position) if on_sea else 0.0)
	var r := position.length()
	# (rising water takes you up with it: a flood, and the face of a tsunami)
	if on_sea and not sink and r < surface_r and _wr_was > 0.0 and surface_r > _wr_was and (world.tide_on or r > _wr_was - 0.7):
		position += u * minf(surface_r - _wr_was, surface_r - r)
		r = position.length()
	# (floating means: the head stays out of the water, whatever the waves do)
	if not sink and wish.dot(u) > -0.3 * sp and r < surface_r and r > surface_r - 0.5:
		position += u * (surface_r - r) * (1.0 - exp(-delta * 7.0))
		r = position.length()
	_wr_was = surface_r
	if on_sea and world.water != null:
		var dr: Vector3 = world.water.drag(position)
		if dr != Vector3.ZERO:
			position = _push_out((position + dr * delta).normalized() * r)
	# buoyancy: the deeper the body is under the surface, the stronger it pushes you up
	# (you float when you do nothing; holding C or swimming down works against it)
	if not sink and wish.dot(u) <= 0.05 and r < surface_r:
		var under := clampf((surface_r - r) / HEIGHT, 0.0, 1.5)
		v3 += u * (0.5 + under * 1.6) * delta * (0.4 if fwd != 0.0 else 1.0) * (1.8 if world.tide_on else 1.0)
	var nxt := position + v3 * delta
	nxt = _push_out(nxt)
	var nr := nxt.length()
	# never above the surface (no flying out of the water), never into the seabed
	if nr > surface_r:
		nxt = nxt.normalized() * surface_r
		var radial := v3.dot(u)
		if radial > 0.0:
			v3 -= u * radial
	var floor_r := world.terrain.surface_radius(nxt) + HEIGHT * 0.3
	if nxt.length() < floor_r:
		nxt = nxt.normalized() * floor_r
		var radial2 := v3.dot(u)
		if radial2 < 0.0:
			v3 -= u * radial2
	position = nxt
	var nu := nxt.normalized()
	fall = v3.dot(nu)
	vel = v3 - nu * fall
	# rings and bubbles
	ripple_t -= delta
	if position.length() > surface_r - 0.38 and v3.length() > 0.4 and ripple_t <= 0.0:
		# swimming at the surface: a small wake of rings, splashes from the strokes
		ripple_t = 0.22 if run else 0.3
		world.add_ripple(position, 0.1 + v3.length() * 0.05, 0.3)
		Effects.splash(world, nu * wr, nu, 0.03 + (0.04 if run else 0.0))
	# diving down from the surface: a swirl of rings
	if r > surface_r - 0.05 and nxt.length() < surface_r - 0.12 and v3.dot(u) < -0.4:
		world.add_ripple(position, 0.25, 0.35)
	bob = 0.0


# ================================================================== solid things
## Trees, rocks, buildings and the capsule are solid (checked along the ground)
func _push_out(p: Vector3) -> Vector3:
	var u := p.normalized()
	var out := p
	var feet_r := position.length()
	for o: Array in world.obstacles_near(p):
		if o.size() > 2 and int(o[2]) >= 2:
			continue                      # (the capsule's rough sphere around a landform; tops only)
		# a rock you are on, or low enough to step onto: not a wall
		if o.size() > 4 and feet_r >= float(o[4]) - STEP_UP:
			continue
		out = _push(out, o[0], float(o[1]), u)
	if capsule:
		out = _push(out, capsule.position, 1.1, u)
	return out


func _push(p: Vector3, c: Vector3, rad: float, u: Vector3) -> Vector3:
	var d := p - c
	if d.length_squared() > 400.0:
		return p
	d -= u * d.dot(u)
	var need := rad + BODY_R
	var l := d.length()
	if l < need and l > 0.001:
		var n := d / l
		var into := vel.dot(n)
		if into < 0.0:
			vel -= n * into
		return p + n * (need - l)
	return p


# ================================================================== the body
func _build_body() -> void:
	suit = Suit.new()
	suit.scale = Vector3.ONE * MODEL_SCALE
	add_child(suit)
	suit.build()
	rig = suit


## Swimming turns the whole body along its way; everything else is in Suit
func _animate(delta: float) -> void:
	if rig == null:
		return
	swim_k = move_toward(swim_k, 1.0 if swimming else 0.0, delta * 2.5)
	air_t = 0.0 if on_ground or swimming else air_t + delta
	if swimming:
		var v3 := vel + up() * fall
		var sw := v3.length()
		# the body lies along the swimming direction, face forward (not on its back):
		# rotating the upright body forward by (90 deg - climb angle) about its right axis
		var u := up()
		var climb := 0.0
		var yaw := 0.0
		if sw > 0.15:
			climb = asin(clampf(v3.dot(u) / sw, -1.0, 1.0))
			var flat := v3 - u * v3.dot(u)
			if flat.length() > 0.05:
				var lx := flat.dot(right())
				var lz := flat.dot(heading)
				yaw = clampf(atan2(-lx, lz), -1.4, 1.4) if lz > -0.2 else 0.0
		var theta := PI * 0.5 - climb if sw > 0.15 else (0.25 if position.length() > world.swim_surface(position) - FLOAT - 0.1 else 0.7)
		rig.rotation.x = lerp_angle(rig.rotation.x, theta, minf(1.0, delta * 4.0))
		rig.rotation.y = lerp_angle(rig.rotation.y, yaw, minf(1.0, delta * 4.0))
		# keep the middle of the body where the explorer is
		var half := 0.46 * MODEL_SCALE
		rig.position = rig.position.lerp(-Vector3(0, cos(rig.rotation.x), sin(rig.rotation.x)).rotated(Vector3.UP, rig.rotation.y) * half, minf(1.0, delta * 8.0))
	else:
		rig.rotation.y = lerp_angle(rig.rotation.y, 0.0, minf(1.0, delta * 6.0))
		rig.rotation.x = lerp_angle(rig.rotation.x, 0.0, minf(1.0, delta * 6.0))
		rig.position = rig.position.lerp(Vector3.ZERO, minf(1.0, delta * 6.0))
	suit.want_hold = carrying
	suit.animate(self, delta)
