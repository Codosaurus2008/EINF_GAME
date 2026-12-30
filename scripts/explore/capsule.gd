class_name Capsule
extends Node3D
## The player's small exploration capsule. Flies freely around a round planet (centre at 0,0,0):
## "up" is always away from the planet centre, so the capsule stays level with the ground.
##   mouse / arrow keys  steer (left/right = turn, up/down = nose up/down)
##   W / S               forward / backward      A / D   slide sideways
##   Space / C (or Ctrl) climb / sink - sink close to flat ground to land
##   Shift               boost
## Touching water: the capsule lands on it and surfs (the result depends on speed, angle and
## how the capsule is tilted). Hitting the ground or rocks too fast damages it or makes it crash.
## Damage and repairs are kept in Game.capsule.

signal impact(kind: String, strength: float, message: String)   # for messages and camera shake

const ACCEL := 26.0
const DRAG := 1.5               # higher = stops faster (top speed = ACCEL / DRAG)
const TURN_KEYS := 1.8          # arrow keys: turning speed (radians per second)
const SIZE := 0.75              # the capsule model is shown at 3/4 of its built size (about 2 m long; was 1.3 m)
const HOVER := 0.9              # lowest height of the capsule's centre above the ground
# hitting solid ground: speed into the surface (m/s)
const SAFE_HIT := 6.0           # below: no damage
const CRASH_HIT := 13.0         # above: crash
# on water
const FLOAT := 0.27             # how high the capsule's centre floats above the water
const WATER_DRAG := 0.07           # (thin, runny water: the capsule glides further)
const TAKEOFF_SPEED := 8.0
const BOOST := 4.5              # Shift: top speed x this (17 -> 78 m/s, smoothly ramped)
const BOOST_RAMP := 2.6         # how fast the boost builds up (it fades a bit slower)
## The capsule stays inside the planet's air: a firm ceiling above the ground (no flying off
## into space - planets are travelled to through the ship's planet selection)
const MAX_ALT := 150.0
const ANCHORED := true          # it stays where it landed (anchored legs): floods wash around it

var world: SphereWorld
var vel := Vector3.ZERO
var beacon: OmniLight3D
var downwash_t := 0.0
var heading := Vector3.FORWARD  # where the nose points, always along the ground
var pitch := 0.0                # nose up (+) / down (-)
var controls := true
var landed := false
## (Dec 24) the monsoon flood lifts it: it floats on the spot, rocks, and settles down again
var lift_want := 0.0
var lift_h := 0.0
var vel_before_crash := Vector3.ZERO
var boost_k := 1.0              # current boost (1 = normal .. BOOST), the camera widens with it
var view_up := Vector3.UP       # "up" the capsule and camera lean to (follows the ground smoothly)
var wave_pitch := 0.0           # floating: the tilt the waves give the capsule
var wave_roll := 0.0
var float_h := 0.0              # floating: height of the wave under the capsule
var noise_t := 0.0
var surfing := false
var diving := false             # under water (Z dives from the surface and comes back up)
var surface_req := false        # Z pressed while diving: swim up to the surface
var _z_prev := false
var touching := false           # was touching the ground / water last frame
var takeoff_t := 0.0            # > 0 while lifting off the water (no landing checks then)
var sensitivity := 0.0028
var t := 0.0
var roll := 0.0
var turn_rate := 0.0
var wake_t := 0.0
var shake := 0.0
var model: Node3D
var legs: Array = []
var flames: Array = []
var headlights: Array = []
var head_glow: OmniLight3D
var spray: CPUParticles3D
var sheets: Array = []          # two side sheets of spray while surfing fast (like a jet ski)
var smoke: CPUParticles3D = null
# the leg rods: their tips scratch frozen lakes and cut through water
var leg_tips: Array = []        # tip of each rod in the leg's own space
var tip_chips: Array = []       # per rod: ice chips and frost powder (emitter)
var tip_spray: Array = []       # per rod: water spray (emitter)
var rod_wet: Array = []         # per rod: in the water last frame
var rod_on_ice: Array = []      # per rod: scratching the ice last frame
var window_mat: StandardMaterial3D


func _ready() -> void:
	_build_model()
	if crashed():
		model.visible = false                    # it was left broken: only smoke remains until repaired


func up() -> Vector3:
	return position.normalized()


func right() -> Vector3:
	return heading.cross(up()).normalized()


## Direction the capsule flies when pressing W
func nose() -> Vector3:
	return heading.rotated(right(), pitch)



func altitude() -> float:
	return position.length() - world.floor_radius(position)


func speed() -> float:
	return vel.length()


## Flying, Descending, Landed, Water surfing, Water takeoff, Crashed
func state() -> String:
	if crashed():
		return "Crashed"
	if diving:
		return "Diving"
	if surfing:
		return "Water surfing"
	if landed:
		return "Landed"
	if takeoff_t > 0.0:
		return "Water takeoff"
	if vel.dot(up()) < -1.0 and altitude() < 20.0:
		return "Descending"
	return "Flying"


func crashed() -> bool:
	return bool(Game.capsule["crashed"])


func hull() -> float:
	return float(Game.capsule["hull"])


## Start somewhere above the ground, nose pointing along `dir`
func place(p: Vector3, dir: Vector3) -> void:
	position = p
	var u := up()
	view_up = u
	heading = (dir - u * dir.dot(u)).normalized()
	if heading.length() < 0.5:
		heading = SphereTerrain.surface_basis(u, 0.0).z
	pitch = 0.0
	vel = Vector3.ZERO
	diving = false
	surfing = world.is_water(position) and altitude() < 1.0
	_orient(0.0)


func steer(rel: Vector2) -> void:
	if not controls:
		return
	var k := 0.55 if surfing else 1.0                    # boats turn slower
	heading = heading.rotated(up(), -rel.x * sensitivity * k)
	turn_rate += -rel.x * sensitivity * 8.0 * k
	pitch = clampf(pitch - rel.y * sensitivity, -0.9, 0.9) if not surfing else 0.0


func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


var door_n: Node3D               # the door on the right side (hinge in front)
var hull_m: ShaderMaterial
var door_k := 0.0
var door_want := 0.0
var no_roof := false            # on the way up to the ship: no ceiling


## Seen from the inside the outer skin is not drawn (the cockpit is its own model)
func set_inside(on: bool) -> void:
	for c in model.get_children():
		if (c is GeometryInstance3D and not flames.has(c)) or c == door_n:
			(c as Node3D).visible = not on
	for l: Node3D in legs:
		l.visible = not on


## The hole in the hull behind the open door
func set_open(on: bool) -> void:
	hull_m.set_shader_parameter("open_k", 1.0 if on else 0.0)


func _process(delta: float) -> void:
	if door_n != null and not is_equal_approx(door_k, door_want):
		door_k = move_toward(door_k, door_want, delta / 0.65)
		door_n.rotation.y = smoothstep(0.0, 1.0, door_k) * 2.2      # (outwards)
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("capsule", _pt)


func _update_frame(delta: float) -> void:
	t += delta
	shake = maxf(0.0, shake - delta * 2.0)
	var u := up()
	heading = (heading - u * heading.dot(u)).normalized()     # keep the nose along the ground
	_update_smoke()
	_rod_contacts(delta)
	var thrust := 0.0
	var side := 0.0
	var lift := 0.0
	var boost := 1.0
	view_up = view_up.slerp(u, minf(1.0, delta * 5.0)).normalized()
	# the engines are loud close to the ground: animals hear the capsule coming
	noise_t -= delta
	if noise_t <= 0.0 and not landed and vel.length() > 4.0 and altitude() < 18.0:
		noise_t = 1.0
		world.make_noise(position - up() * altitude(), clampf(vel.length() / 15.0, 0.5, 2.5))
	if controls and not crashed():
		thrust = _key(KEY_W) - _key(KEY_S)
		side = _key(KEY_D) - _key(KEY_A)
		lift = _key(KEY_SPACE) - maxf(_key(KEY_C), _key(KEY_CTRL))
		boost = BOOST if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
		var turn := _key(KEY_RIGHT) - _key(KEY_LEFT)
		var tilt := _key(KEY_UP) - _key(KEY_DOWN)
		if turn != 0.0 or tilt != 0.0:
			steer(Vector2(turn, -tilt) * TURN_KEYS * delta / sensitivity)
	# the boost builds up and fades smoothly (no jolt)
	boost_k = move_toward(boost_k, boost, delta * BOOST_RAMP * (1.0 if boost > boost_k else 1.4))
	boost = boost_k
	# Z: dive from the water surface / swim back up
	var z_now := controls and not crashed() and Input.is_physical_key_pressed(KEY_Z)
	if z_now and not _z_prev:
		if surfing and _sea_here(position) and world.swim_depth(position) > 3.0:
			_start_dive()
		elif diving:
			surface_req = true
	_z_prev = z_now
	if diving:
		_dive(delta, thrust, side, lift, boost)
		_orient(delta)
		return
	if surfing:
		_surf(delta, thrust, side, lift, boost)
		_orient(delta)
		return
	if (landed or crashed()) and world.flood and world.flood.busy() and not ANCHORED:
		# caught by a flood on the ground: the capsule floats up and drifts with the current
		var fd := world.flood.depth_at(position)
		if fd > 0.22:
			var fl := world.flood.flow_at(position)
			var np := position + fl * delta * 0.45
			position = np.normalized() * (world.terrain.surface_radius(np) + fd + 0.12)
			shake = maxf(shake, clampf(fl.length() * 0.035, 0.03, 0.3))
			wave_roll = sin(t * 1.9) * clampf(fl.length() * 0.05, 0.02, 0.2)
			if not crashed() and (thrust != 0.0 or lift > 0.0 or side != 0.0):
				landed = false
				vel = u * 4.0
			_orient(delta)
			return
	if landed or crashed():
		vel = Vector3.ZERO
		landed = true
		# (Dec 26) it floats on any flood, also on the water a tsunami throws over the land - quickly enough
		# that the wave runs under it and not over it
		var up_to := lift_want
		if world.flood != null and not world.tide_on:
			up_to = maxf(up_to, clampf(world.flood.depth_at(position) - 0.25, 0.0, 14.0))
		lift_h = move_toward(lift_h, up_to, delta * maxf(1.6, absf(up_to - lift_h) * 4.0))
		position = u * (world.floor_radius(position) + HOVER - 0.2 + lift_h)
		if not crashed() and (thrust != 0.0 or lift > 0.0 or side != 0.0):
			landed = false
			vel = u * 4.0
		_orient(delta)
		return
	if takeoff_t > 0.0:
		takeoff_t -= delta
		vel += u * 9.0 * delta                       # the capsule keeps climbing away from the water
		if takeoff_t <= 0.0 and altitude() < HOVER + 1.0:
			takeoff_t = 0.2                          # not clear yet: stay in takeoff a bit longer
	var r := right()
	# at high speed the sideways push stays normal, so steering stays calm
	var acc := nose() * thrust * ACCEL * boost + r * side * ACCEL * 0.7 + u * lift * ACCEL * 0.8
	vel += acc * delta
	vel *= exp(-DRAG * delta)
	# fast flight: sideways drift is damped harder, the capsule follows its nose
	if boost > 1.05:
		var sidev := vel.dot(r)
		vel -= r * sidev * minf(1.0, delta * 1.5 * (boost - 1.0))
	# keeps its height when nothing is pressed (feels like a hovering craft)
	if lift == 0.0 and thrust == 0.0:
		var radial := vel.dot(u)
		vel -= u * radial * minf(1.0, delta * 2.0)
	# flying low over the sea: the engines' downwash pushes rings into the water and whips up
	# spray; flying fast leaves a wake
	if world.water != null and world.is_water(position):
		var over := position.length() - world.water_radius()
		downwash_t -= delta
		if over < 3.5 and downwash_t <= 0.0:
			var k := (1.0 - over / 3.5)
			var sp := vel.length()
			downwash_t = 0.12 if sp > 6.0 else 0.25
			var surf := u * world.water_radius()
			world.add_ripple(surf, 0.15 + k * 0.5, 0.5 + k * 0.8)
			if k > 0.35:
				var back := -vel.normalized() if sp > 1.0 else Vector3.ZERO
				Effects.spray(world, surf, u, back, k * (0.4 + minf(sp / 20.0, 1.0)))
	# fast: move in small steps and check the ground after each one (no flying through hills)
	var steps := clampi(int(ceil(vel.length() * delta / 0.8)), 1, 12)
	for i in steps:
		position += vel * delta / steps
		_collide()
		if landed or crashed() or surfing:
			break
	_orient(delta)


# ================================================================== water: landing and surfing
func _surf(delta: float, thrust: float, side: float, lift: float, boost: float) -> void:
	var u := up()
	vel -= u * vel.dot(u)
	vel += (heading * thrust * ACCEL * 0.55 * boost + right() * side * ACCEL * 0.25) * delta
	vel *= exp(-WATER_DRAG * delta)
	# the nose slowly pulls the movement round when steering (like a boat)
	var sp := vel.length()
	if sp > 0.1:
		vel = vel.lerp(heading * sp * signf(vel.dot(heading) + 0.001), minf(1.0, delta * 1.2))
	var nxt := position + vel * delta
	if not world.is_water(nxt):
		# reached the beach: stop there (and land if slow)
		var into := sp
		vel = Vector3.ZERO
		surfing = false
		if into > SAFE_HIT:
			_hit_ground(into, "the shore")
		landed = true
		return
	# floats on the real waves: rides up and down with them, tilts with their slope, and is
	# pushed gently down the wave faces; water holds it back more the faster it goes
	var hw := world.wave_at(nxt)
	var hf := world.wave_at(nxt + heading * 0.6)
	var hb := world.wave_at(nxt - heading * 0.6)
	var hr := world.wave_at(nxt + right() * 0.45)
	var hl := world.wave_at(nxt - right() * 0.45)
	wave_pitch = lerpf(wave_pitch, atan2(hf - hb, 1.2), minf(1.0, delta * 6.0))
	wave_roll = lerpf(wave_roll, atan2(hr - hl, 0.9), minf(1.0, delta * 6.0))
	float_h = lerpf(float_h, hw, minf(1.0, delta * 8.0))
	position = nxt.normalized() * (world.water_radius() + FLOAT + float_h)
	var down_slope := heading * (hb - hf) / 1.2 + right() * (hl - hr) / 0.9
	vel += down_slope * world.gravity * 0.35 * delta
	vel *= exp(-0.012 * sp * delta)
	pitch = 0.0
	# wake: the hull pushes the water every frame. A push that moves along with the capsule
	# draws the real V-shaped wake in the simulated waves (like behind a boat), and the hull
	# leaves a trail of white foam (thicker the faster). Now and then a ring behind the stern.
	if sp > 0.8:
		var stern := (position - heading * 0.55).normalized() * world.water_radius()
		world.water_wake(stern, clampf(0.01 + sp * 0.0028, 0.01, 0.09), clampf(0.2 + sp / 30.0, 0.2, 0.6),
			clampf(0.6 + sp * 0.02, 0.6, 1.3))
		if sp > 6.0:
			# the two sheets of spray leave two foam lines that spread out (the V behind a jet ski)
			for sx: float in [-1.0, 1.0]:
				var side_p := (position - heading * 1.0 + right() * sx * (0.5 + sp * 0.02)).normalized() * world.water_radius()
				world.water_wake(side_p, 0.0, clampf(sp / 30.0, 0.12, 0.55), clampf(0.3 + sp * 0.01, 0.3, 0.65))
	wake_t -= delta
	if sp > 1.5 and wake_t <= 0.0:
		wake_t = 0.3
		world.add_ripple(position - heading * 0.7, clampf(sp / 22.0, 0.12, 0.8), 0.6)
	spray.emitting = sp > 2.5
	spray.color = Color(1, 1, 1, clampf(sp / 20.0, 0.25, 1.0))
	spray.gravity = -u * 6.0
	for shp: CPUParticles3D in sheets:
		shp.emitting = sp > 7.0
		shp.initial_velocity_min = 1.0 + sp * 0.08
		shp.initial_velocity_max = 2.5 + sp * 0.18
		shp.gravity = -u * 7.0
		shp.color = Color(1, 1, 1, clampf((sp - 6.0) / 14.0, 0.2, 1.0))
	# take off again
	if lift > 0.0 and not crashed():
		if sp >= TAKEOFF_SPEED:
			# water takeoff: its own state - no landing checks until the capsule is clear of the water
			surfing = false
			takeoff_t = 1.2
			spray.emitting = false
			vel += u * 7.0
			position += u * 0.3
			world.splash(position, 0.5 + sp / 25.0)
			world.add_ripple(position - heading * 1.5, clampf(sp / 15.0, 0.3, 1.5))
			Effects.spray(world, position.normalized() * world.water_radius(), u, -heading, 1.2 + sp / 20.0)
			impact.emit("takeoff", 0.0, "")
		elif int(t * 2.0) % 4 == 0 and fmod(t, 0.5) < delta:
			impact.emit("info", 0.0, "Need more speed to take off from the water (W).")


## Is p over the open sea (not a lake or a stream)?
func _sea_here(p: Vector3) -> bool:
	return absf(world.swim_surface(p) - world.water_radius()) < 0.01


## The capsule goes under: it sinks with its nose a little down and keeps a part of its speed
func _start_dive() -> void:
	var u := up()
	surfing = false
	diving = true
	surface_req = false
	pitch = -0.3
	vel -= u * vel.dot(u)
	vel = vel * 0.6 - u * 2.0
	spray.emitting = false
	for shp: CPUParticles3D in sheets:
		shp.emitting = false
	world.splash(position, 0.35)
	world.add_ripple(position, 0.5, 0.8)
	impact.emit("info", 0.0, "Diving. W swims where the nose points, Space / C up and down, Z back to the surface.")


## Under water: the capsule swims like a small submarine in thin water - mouse / arrows aim
## the nose (also up and down), W S forward and back, A D sideways, Space up, C down, Shift
## faster, Z up to the surface. It glides on after you let go. The seabed, reefs and rocks stop it.
func _dive(delta: float, thrust: float, side: float, lift: float, boost: float) -> void:
	var u := up()
	var sr := world.swim_surface(position)
	if sr == -INF or not _sea_here(position):
		# (drifted into a lake, a flood or onto a beach: up to the surface there, or onto the ground)
		diving = false
		surface_req = false
		pitch = 0.0
		if world.is_water(position) and sr > -INF and absf(sr - world.water_radius()) < 0.5:
			surfing = true
			position = u * (sr + FLOAT)
			vel -= u * vel.dot(u)
		else:
			landed = true
			vel = Vector3.ZERO
			position = u * (world.floor_radius(position) + HOVER - 0.2)
		return
	var surf_r := sr + world.wave_at(position)
	if surface_req:
		lift = 1.0
	var bk := minf(boost, 2.2)
	var acc := nose() * thrust * ACCEL * 0.55 * bk + right() * side * ACCEL * 0.35 + u * lift * ACCEL * 0.45
	vel += acc * delta
	vel *= exp(-0.5 * delta)                         # thin water: it glides far
	if thrust == 0.0 and side == 0.0 and lift == 0.0:
		vel -= u * vel.dot(u) * minf(1.0, delta * 0.8)   # (hangs in the water when nothing is pressed)
	var nxt := position + vel * delta
	# the seabed
	var floor_r := world.terrain.surface_radius(nxt) + 0.65
	if nxt.length() < floor_r:
		var nu := nxt.normalized()
		nxt = nu * floor_r
		var into := vel.dot(nu)
		if into < 0.0:
			vel -= nu * into
			vel *= 0.97
	# reefs, rocks, pillars: slide around them
	for o: Array in world.obstacles_near(nxt):
		if o.size() > 2 and int(o[2]) == 1:
			continue
		var c: Vector3 = o[0]
		var d := nxt - c
		var rr := float(o[1]) + 0.75
		if d.length_squared() < rr * rr and d.length_squared() > 0.0001:
			var n2 := d.normalized()
			nxt = c + n2 * rr
			var into2 := vel.dot(n2)
			if into2 < 0.0:
				vel -= n2 * into2
	# the surface: swimming up through it brings the capsule out on top (it floats again)
	var top_r := surf_r - 0.3
	if nxt.length() > top_r:
		var nu2 := nxt.normalized()
		if lift > 0.0 or vel.dot(nu2) > 1.0 or surface_req:
			diving = false
			surface_req = false
			surfing = true
			position = nu2 * (world.water_radius() + FLOAT + world.wave_at(nxt))
			float_h = world.wave_at(nxt)
			vel -= nu2 * vel.dot(nu2)
			pitch = 0.0
			world.splash(position, 0.3 + vel.length() / 40.0)
			world.add_ripple(position, 0.4, 0.7)
			impact.emit("info", 0.0, "Floating on the water. W surf, Z dive again.")
			return
		nxt = nu2 * top_r
		var rad := vel.dot(nu2)
		if rad > 0.0:
			vel -= nu2 * rad
	position = nxt
	# near the surface a fast capsule still draws a wake
	wake_t -= delta
	var sp := vel.length()
	if sp > 3.0 and wake_t <= 0.0 and surf_r - position.length() < 1.5:
		wake_t = 0.2
		world.water_wake(position.normalized() * world.water_radius(), 0.012, 0.15, 0.6)


## First touch of the water: perfect, hard or failed landing
func _water_landing(v: Vector3) -> void:
	var u := up()
	var down := -v.dot(u)
	var flat_v := v - u * v.dot(u)
	var flat := flat_v.length()
	var spd := v.length()
	var angle := rad_to_deg(atan2(down, maxf(flat, 0.01)))
	var belly_first := pitch > -0.4 and absf(roll) < 0.45       # underside meets the water
	var keep := 0.85
	var size := 0.0
	var dmg := 0.0
	var kind := ""
	var msg := ""
	if down < 4.0 and spd < 12.0:
		# settling down slowly (straight down, hovering in): always a soft touch-down
		kind = "perfect"
		keep = 0.9
		size = 0.4 + spd / 20.0
		msg = ""
	elif angle < 28.0 and spd < 40.0 and belly_first:
		kind = "perfect"
		keep = 0.88
		size = 0.6 + spd / 20.0
		msg = "Perfect water landing!" if spd > 6.0 else ""
	elif angle < 55.0 and spd < 58.0:
		kind = "hard"
		keep = 0.45
		size = 1.4 + spd / 18.0
		if spd > 28.0 or angle > 40.0 or not belly_first:
			dmg = 4.0 + spd * 0.25
		msg = "Hard water landing!" + (" Hull -%d%%" % int(dmg) if dmg > 0.0 else "")
	else:
		kind = "failed"
		keep = 0.12
		size = 2.6 + spd / 15.0
		dmg = clampf(22.0 + spd * 0.6 + (10.0 if not belly_first else 0.0), 25.0, 75.0)
		msg = "Violent splashdown! Hull -%d%%" % int(dmg)
	vel = flat_v * keep
	surfing = true
	pitch = 0.0
	position = u * (world.water_radius() + FLOAT)
	world.splash(position, size)
	world.add_ripple(position, clampf(size * 0.6, 0.3, 2.5))
	# the hull slams into the water: a deep push (rings spread out over the real waves) and a
	# patch of white foam that drifts apart; fast and flat = spray thrown out to both sides
	world.water_wake(position, clampf(0.04 + size * 0.05, 0.04, 0.35), clampf(0.25 + size * 0.12, 0.25, 0.5), clampf(0.6 + size * 0.3, 0.6, 2.0))
	if flat > 8.0:
		for sx: float in [-1.0, 1.0]:
			Effects.spray(world, position.normalized() * world.water_radius() + right() * sx * 0.4, u, (right() * sx - flat_v.normalized()).normalized(), clampf(flat / 20.0, 0.4, 2.0))
	if size > 1.0:
		world.add_ripple(position + flat_v.normalized() * 3.0, clampf(size * 0.4, 0.2, 1.5))
	shake = clampf(size * 0.25, 0.0, 1.0)
	if dmg > 0.0:
		Game.capsule_damage(dmg, false)
		if crashed():
			msg = "The capsule is badly damaged and drifts on the water. It needs a repair."
			_crash_effects(0.8, false)
	impact.emit(kind, size, msg)


# ================================================================== solid ground: landing, damage, crash
func _collide() -> void:
	var u := up()
	var floor_r := world.floor_radius(position)
	var r := position.length()
	var contact := false
	if r < floor_r + HOVER:
		contact = true
		if world.is_water(position):
			# only a real landing: not while taking off and only when coming down (or level)
			if takeoff_t > 0.0 or vel.dot(u) > 0.2:
				position = u * (floor_r + HOVER)
				var up_v := vel.dot(u)
				if up_v < 0.0:
					vel -= u * up_v
			else:
				_water_landing(vel)
			touching = true
			return
		var n := world.terrain.normal_at(position)
		var into := -vel.dot(n)
		if not touching and into > SAFE_HIT:
			_hit_ground(into, "the ground")
		position = u * (floor_r + HOVER)
		var radial := vel.dot(u)
		if radial < 0.0:
			vel -= u * radial
		var push := vel.dot(n)
		if push < 0.0:
			vel -= n * push * 0.6
		# landing: slow, low and sinking on fairly flat ground
		var flat_speed := (vel - u * vel.dot(u)).length()
		if flat_speed < 3.0 and controls and (Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)) \
				and world.can_land(position):
			landed = true
	# the ceiling: the capsule can't leave the planet's air
	if not no_roof and r > floor_r + MAX_ALT:
		position = u * (floor_r + MAX_ALT)
		var radial2 := vel.dot(u)
		if radial2 > 0.0:
			vel -= u * radial2
	# big trees, rocks and buildings
	for o: Array in world.obstacles_near(position):
		if o.size() > 2 and int(o[2]) == 1:
			continue                      # (detailed outlines are for walkers)
		var c: Vector3 = o[0]
		var d := position - c
		var rr := float(o[1]) + 0.9
		if d.length_squared() < rr * rr:
			var n2 := d.normalized()
			var into2 := -vel.dot(n2)
			if into2 > SAFE_HIT:
				_hit_ground(into2, "an obstacle")
			position = c + n2 * rr
			if into2 > 0.0:
				vel += n2 * into2 * 1.3                 # bounce off
			contact = true
	touching = contact


## Too fast into something solid: damage, or a crash
func _hit_ground(into: float, what: String) -> void:
	var u := up()
	vel_before_crash = vel
	var steep := pitch < -0.5
	var dmg := (into - SAFE_HIT) * 7.0 * (1.4 if steep else 1.0)
	var crash := into > CRASH_HIT or (steep and into > CRASH_HIT * 0.8)
	Effects.sparks(world, position - u * 0.8, u, into / 6.0)
	Effects.dust(world, position - u * 0.9, u, world.ground_color(position), into / 6.0)
	shake = clampf(into / 12.0, 0.2, 1.0)
	world.play_sfx("crash" if crash else "thud", clampf(into / 14.0, 0.3, 1.0))
	Game.capsule_damage(dmg, crash)
	if crashed():
		vel = Vector3.ZERO
		landed = true
		_crash_effects(1.0, true)
		impact.emit("crash", into, "CRASH! The capsule hit %s at %d m/s and can't fly until it is repaired." % [what, int(into)])
	else:
		vel *= 0.35
		impact.emit("damage", into, "Hard impact on %s! Hull -%d%%" % [what, int(dmg)])


func _crash_effects(k: float, on_ground: bool) -> void:
	var u := up()
	Effects.sparks(world, position, u, 2.5 * k)
	Effects.debris(world, position + u * 0.5, u, int(6 * k) + 2, world)
	if on_ground:
		# hitting solid ground at crash speed: a big explosion (never for water landings),
		# and the capsule breaks into pieces that fly off
		Effects.explosion(world, position - u * 0.6, u)
		Effects.shatter(world, model, position, u, vel_before_crash)
		model.visible = false
		for hl: SpotLight3D in headlights:
			hl.visible = false
	shake = 1.0


## A crashed or badly damaged capsule smokes
func _update_smoke() -> void:
	var want := crashed() or hull() < 40.0
	if want and smoke == null:
		smoke = Effects.smoke(self, Vector3(0, 0.6, -0.6))
	elif not want and smoke != null:
		smoke.queue_free()
		smoke = null
	if smoke:
		smoke.gravity = up() * 0.5
		smoke.color = Color(1, 1, 1, 1.0 if crashed() else 0.5)


# ================================================================== the leg rods touching ice and water
## Every frame: where the tips of the leg rods are. A tip in liquid water (sea, lake, river)
## splashes when it goes in, then throws up spray and draws a wake with foam while it cuts
## through. A tip on a frozen lake while moving scratches a groove into the ice, ice chips and
## frost fly and the ice screeches. Water and ice hold the capsule back a little.
func _rod_contacts(delta: float) -> void:
	if not surfing:
		spray.emitting = false
		for shp: CPUParticles3D in sheets:
			shp.emitting = false
	if world == null or legs.is_empty():
		return
	var u := up()
	var sp := vel.length()
	var vdir := vel / sp if sp > 0.05 else heading
	var flat_v := vel - u * vel.dot(u)
	var flat := flat_v.length()
	var wet_n := 0
	var ice_n := 0
	var active := model != null and model.visible and not crashed() and not surfing and not landed
	for i in legs.size():
		var leg: Node3D = legs[i]
		var chips: CPUParticles3D = tip_chips[i]
		var spr: CPUParticles3D = tip_spray[i]
		var wet := false
		var ice := false
		var tip := Vector3.ZERO
		var ws := -INF
		if active and leg.scale.y > 0.6:
			tip = leg.global_transform * (leg_tips[i] as Vector3)
			ws = world.liquid_surface(tip)
			if ws > -INF and tip.length() < ws + 0.04:
				wet = true
			elif flat > 0.4 and world.is_ice(tip) and tip.length() < world.floor_radius(tip) + 0.08:
				ice = true
		# --- water: a splash when the rod goes in, spray and a wake while it cuts through
		if wet:
			var tu := tip.normalized()
			var surf := tu * ws
			wet_n += 1
			if not bool(rod_wet[i]):
				world.splash(surf, clampf(0.1 + sp * 0.025, 0.08, 0.9))
			spr.global_position = surf
			spr.direction = (tu * 1.1 - vdir * 0.9).normalized()
			spr.gravity = -tu * 8.5
			spr.initial_velocity_min = 0.6 + flat * 0.12
			spr.initial_velocity_max = 1.5 + flat * 0.3
			spr.emitting = flat > 0.8
			world.water_wake(surf, clampf(0.006 + flat * 0.0016, 0.006, 0.05), clampf(0.12 + flat / 30.0, 0.1, 0.7), 0.35)
		else:
			spr.emitting = false
		rod_wet[i] = wet
		# --- ice: the rod scratches a groove, chips and frost powder fly, the ice screeches
		if ice:
			var tu2 := tip.normalized()
			var fr := world.floor_radius(tip)
			var on_ice := tu2 * fr
			var press := clampf((fr + 0.08 - tip.length()) / 0.08, 0.0, 1.0) * 0.5 + clampf(flat / 25.0, 0.0, 0.5)
			ice_n += 1
			if world.ice_marks:
				world.ice_marks.scratch(i, on_ice, press)
			chips.global_position = on_ice + tu2 * 0.02
			chips.direction = (tu2 * 0.8 - vdir).normalized()
			chips.gravity = -tu2 * 9.0
			chips.initial_velocity_min = 0.5 + flat * 0.08
			chips.initial_velocity_max = 1.4 + flat * 0.2
			chips.emitting = true
		else:
			chips.emitting = false
			if bool(rod_on_ice[i]) and world.ice_marks:
				world.ice_marks.lift(i)
		rod_on_ice[i] = ice
	# the water and the ice hold the capsule back a little; scraping makes it shake
	if wet_n > 0:
		vel *= exp(-0.03 * wet_n * delta)
	if ice_n > 0:
		vel -= flat_v * minf(1.0, 0.12 * ice_n * delta)
		shake = maxf(shake, 0.05 + clampf(flat / 40.0, 0.0, 0.12))
		if world.ice_marks:
			world.ice_marks.scrape = clampf(0.25 + flat / 20.0, 0.0, 1.0) * clampf(ice_n / 2.0, 0.5, 1.0)
			world.ice_marks.scrape_pitch = 0.85 + clampf(flat / 30.0, 0.0, 0.6)


## Particles at the tip of a rod: ice chips and frost powder, or water spray
func _tip_emitter(ice: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.top_level = true
	p.local_coords = false
	p.emitting = false
	p.amount = 48 if ice else 64
	p.lifetime = 0.55 if ice else 0.75
	p.spread = 28.0 if ice else 22.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.4
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.5
	p.mesh = Particles.soft_quad(0.03 if ice else 0.06)
	p.material_override = Particles.material(Color.WHITE, false)
	var g := Gradient.new()
	if ice:
		g.set_color(0, Color(0.97, 1.0, 1.0, 1.0))
		g.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	else:
		g.set_color(0, Color(1, 1, 1, 0.9))
		g.set_color(1, Color(0.88, 0.95, 1.0, 0.0))
	p.color_ramp = g
	if not ice:
		Effects.water_drops(p, 0.08)
		p.amount = 90
	add_child(p)
	return p


# ================================================================== looks
func _orient(delta: float) -> void:
	var u := view_up
	var h := (heading - u * heading.dot(u)).normalized()
	if h.length() < 0.5:
		h = heading
	basis = Basis(u.cross(h).normalized(), u, h)
	if lift_h > 0.02 and landed:
		var fk := minf(1.0, lift_h)
		basis = basis * Basis.from_euler(Vector3(sin(t * 1.15) * 0.045 + sin(t * 0.71 + 1.0) * 0.03, sin(t * 0.33) * 0.05, sin(t * 0.93 + 2.0) * 0.06) * fk)
		position += u * sin(t * 1.4) * 0.05 * fk
	turn_rate = lerpf(turn_rate, 0.0, minf(1.0, delta * 4.0))
	var side_v := vel.dot(right())
	var lean := 0.12 if surfing else 0.25
	roll = lerpf(roll, clampf(-turn_rate * lean - side_v * 0.03, -0.5, 0.5), minf(1.0, delta * 5.0))
	if crashed() and not surfing:
		roll = lerpf(roll, 0.35, minf(1.0, delta * 2.0))          # lying a bit on its side
	if model:
		var nose_up := clampf(vel.length() / 25.0, 0.0, 0.18) if surfing else 0.0
		var wp := wave_pitch if surfing else 0.0
		var wr := wave_roll if surfing else 0.0
		model.rotation = Vector3(-pitch * 0.45 - clampf(vel.dot(heading) * 0.008, -0.15, 0.15) - nose_up - wp, 0, roll + wr)
		var sh := Vector3(sin(t * 53.0), sin(t * 47.0), cos(t * 59.0)) * shake * 0.05
		model.position = sh + Vector3(0, (0.0 if landed or surfing else sin(t * 2.0) * 0.06), 0)
		if surfing:
			model.position.y += sin(t * 1.7) * 0.015          # (the real waves do the rest)
		var out := 1.0 if (landed or altitude() < 4.0) and not surfing else 0.0
		for l: Node3D in legs:
			l.scale.y = lerpf(l.scale.y, maxf(out, 0.05), minf(1.0, delta * 4.0))
		if beacon:
			# blinking parking light (only when parked)
			beacon.light_energy = (1.3 if fmod(t, 1.4) < 0.18 else 0.0) if landed and not crashed() and not controls else 0.0
		var power := clampf(vel.length() / 20.0, 0.15, 1.0) if not (landed or crashed()) else 0.0
		for f: MeshInstance3D in flames:
			f.scale = Vector3(1, 1, 1) * (0.6 + power * (0.7 + 0.3 * sin(t * 40.0 + f.position.x)))
			f.visible = not (landed or crashed()) and not (surfing and vel.length() < 1.0)


## Headlights: on while you are in the capsule, brighter when it is dark
## After a repair: the capsule is whole again
func restore() -> void:
	if model:
		model.visible = true


func set_lights(on: bool, darkness: float) -> void:
	for l: SpotLight3D in headlights:
		l.visible = on
		l.light_energy = lerpf(1.2, 7.0, darkness) * 1.75 * (0.4 if crashed() else 1.0)
	head_glow.visible = on
	head_glow.light_energy = 0.35 * darkness * (0.4 if crashed() else 1.0)


func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	model.scale = Vector3.ONE * SIZE
	# (Dec 23) one design with your suit: white shells, orange marks, gold glass, dark joints
	window_mat = WorldProps.std(Color("#c9a56a"), 0.2, 0.0, Color("#e8a552"), 1.0)
	var kit := _hull_kit()
	var hm := MeshInstance3D.new()
	hm.mesh = kit.mesh()
	var hmat := Suit.make_mat()
	hmat.shader = _hull_shader()
	hull_m = hmat
	hmat.set_shader_parameter("wsize", 1.7)
	var sc0 := Vector3(0.0, -0.75, -0.55).normalized()
	hmat.set_shader_parameter("scorch", Vector4(sc0.x, sc0.y, sc0.z, 0.85))
	hm.material_override = hmat
	model.add_child(hm)
	# the canopy: the same mirror glass as your visor
	var vm := ShaderMaterial.new()
	vm.shader = ShaderStore.of(Suit.VISOR)
	WorldProps.part(model, _canopy(), vm, Vector3.ZERO)
	# the right door swings open on its front edge
	var hinge := Vector3(-0.945, DOOR_C.y, DOOR_C.x + DOOR_H.x + 0.012)
	door_n = Node3D.new()
	door_n.position = hinge
	model.add_child(door_n)
	var dk := Suit.Kit.new()
	_door_kit(dk, -1.0, hinge)
	var dm := MeshInstance3D.new()
	dm.mesh = dk.mesh()
	dm.material_override = hm.material_override
	door_n.add_child(dm)
	# cabin light in the small side windows
	for sx: float in [-1.0, 1.0]:
		var wp := Vector3(sx * 0.952, 0.17, -0.12)
		WorldProps.part(door_n if sx < 0.0 else model, WorldProps.cyl(0.115, 0.115, 0.03, 20), window_mat, wp - hinge if sx < 0.0 else wp, Vector3(0, 0, PI * 0.5))
		var nm := Label3D.new()
		nm.text = "К СОЛНЦУ"
		nm.font = UI.bold_font()
		nm.font_size = 64
		nm.pixel_size = 0.0021
		nm.modulate = Color("#9a3324")
		nm.outline_size = 0
		nm.shaded = true
		nm.double_sided = false
		nm.position = Vector3(sx * 0.895, 0.03, 0.52)
		nm.rotation = Vector3(0, sx * (PI * 0.5 - 0.28), 0)
		nm.visibility_range_end = 30.0
		model.add_child(nm)
		# its number on the fin
		var no := Label3D.new()
		no.text = "01"
		no.font = UI.bold_font()
		no.font_size = 96
		no.pixel_size = 0.0021
		no.modulate = Color("#2f2b27")
		no.outline_size = 0
		no.shaded = true
		no.double_sided = false
		no.transform = Transform3D(Basis.from_euler(Vector3(-0.42, 0, 0)) * Basis(Vector3.UP, sx * PI * 0.5), Vector3(sx * 0.0365, 0.78, -0.79))
		no.visibility_range_end = 30.0
		model.add_child(no)
	# fins and engines
	for sx: float in [-1.0, 1.0]:
		var f := Jet.make(0.17, 1.1, Color(1.0, 0.93, 0.80), Color(1.0, 0.46, 0.14))
		f.position = Vector3(sx * 0.55, -0.15, -1.55)
		f.rotation = Vector3(PI * 0.5, 0, 0)
		model.add_child(f)
		flames.append(f)
		# headlight housings
		WorldProps.part(model, WorldProps.cyl(0.09, 0.09, 0.02, 12), WorldProps.std(Color("#fff8e0"), 0.2, 0.0, Color("#fff4d0"), 4.0),
			Vector3(sx * 0.42, -0.25, 1.29), Vector3(PI / 2, 0, 0))
	# (Dec 24) both lamps shine as one light from the middle (they overlapped anyway) and it comes with a
	# weak glow that reaches just as far: the same kind of light as your helmet lamp, so the graphics
	# driver has nothing new to prepare when it gets dark
	var hl := SpotLight3D.new()
	hl.position = Vector3(0, -0.25, 1.3)
	hl.rotation = Vector3(-0.22, PI, 0)        # a spot light shines along -Z: turn it to the front (+Z), a bit down
	hl.spot_range = 70.0
	hl.spot_angle = 42.0
	hl.spot_attenuation = 0.9
	hl.light_color = Color("#fff4e0")
	hl.shadow_enabled = true
	model.add_child(hl)
	headlights.append(hl)
	head_glow = OmniLight3D.new()
	head_glow.position = Vector3(0, -0.1, 1.7)
	head_glow.omni_range = 120.0
	head_glow.omni_attenuation = 2.2
	head_glow.light_color = Color("#fff4e0")
	head_glow.visible = false
	model.add_child(head_glow)
	WorldProps.part(model, WorldProps.sphere(0.08, 8, 4), WorldProps.std(Color("#a8431f"), 0.3, 0.0, Color("#d9702c"), 1.0), Vector3(0, 1.0, -0.95))
	# parking beacon: blinks while the capsule stands parked, so you can see it from afar
	beacon = OmniLight3D.new()
	beacon.light_color = Color("#ffb347")
	beacon.omni_range = 4.0
	beacon.light_cull_mask = 0xFFFFF & ~Cockpit.CABIN       # (it sits on the roof: no light in the cabin)
	beacon.light_energy = 0.0
	beacon.position = Vector3(0, 1.15, -0.95)
	model.add_child(beacon)
	# landing legs (fold away in flight)
	for i in 3:
		var a := TAU * i / 3.0 + PI / 6.0
		var leg := Node3D.new()
		leg.position = Vector3(cos(a) * 0.6, -0.55, sin(a) * 0.8)
		model.add_child(leg)
		var lk := Suit.Kit.new()
		var foot := Vector3(cos(a) * 0.12, -0.6, sin(a) * 0.12)
		lk.add(Suit.hose([Vector3(0, 0.05, 0), foot * 0.5], 0.062, 14), Suit.HARD, Suit.SHELL)
		lk.add(Suit.hose([foot * 0.42, foot], 0.036, 12), Suit.GREY, Suit.METAL)
		lk.add(Suit.hose([foot * 0.46, foot * 0.54], 0.071, 14), Suit.ORANGE, Suit.SHELL)
		lk.add(Suit.hose([Vector3(-sin(a) * 0.16, 0.02, cos(a) * 0.16), foot * 0.72], 0.018, 8), Suit.DARK, Suit.RUBBER)
		lk.add(Suit.hose([Vector3(sin(a) * 0.16, 0.02, -cos(a) * 0.16), foot * 0.72], 0.018, 8), Suit.DARK, Suit.RUBBER)
		lk.add(Suit.turned([Vector2(0.001, 0.05), Vector2(0.07, 0.045), Vector2(0.15, 0.012), Vector2(0.165, -0.004), Vector2(0.16, -0.03), Vector2(0.001, -0.032)], 20), Suit.DARK, Suit.RUBBER, Suit.at(foot))
		lk.add(Suit.turned([Vector2(0.15, 0.014), Vector2(0.169, 0.0), Vector2(0.169, -0.01)], 20), Suit.ORANGE, Suit.SHELL, Suit.at(foot))
		var lmi := MeshInstance3D.new()
		lmi.mesh = lk.mesh()
		lmi.material_override = hm.material_override
		leg.add_child(lmi)
		legs.append(leg)
		leg_tips.append(Vector3(cos(a) * 0.12, -0.63, sin(a) * 0.12))
		rod_wet.append(false)
		rod_on_ice.append(false)
		tip_chips.append(_tip_emitter(true))
		tip_spray.append(_tip_emitter(false))
	# spray behind the capsule while surfing
	spray = CPUParticles3D.new()
	spray.amount = 70
	spray.lifetime = 1.0
	spray.local_coords = false
	spray.emitting = false
	spray.position = Vector3(0, -0.5, -1.4)
	spray.direction = Vector3(0, 0.8, -1)
	spray.spread = 25.0
	spray.initial_velocity_min = 1.0
	spray.initial_velocity_max = 3.2
	spray.scale_amount_min = 0.5
	spray.scale_amount_max = 1.6
	spray.mesh = Particles.soft_quad(0.12)
	spray.material_override = Particles.material(Color.WHITE, false)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.8))
	g.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	spray.color_ramp = g
	Effects.natural_water(spray)
	spray.mesh = Particles.soft_quad(0.2)
	add_child(spray)
	# the two white sheets of spray thrown out to both sides behind the capsule when it surfs
	# fast (the V of spray behind a jet ski)
	for sx: float in [-1.0, 1.0]:
		var sh := CPUParticles3D.new()
		sh.amount = 110
		sh.lifetime = 1.1
		sh.local_coords = false
		sh.emitting = false
		sh.position = Vector3(sx * 0.32, -0.42, -0.35)
		sh.direction = Vector3(sx * 0.75, 0.75, -1.0)
		sh.spread = 14.0
		sh.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		sh.emission_box_extents = Vector3(0.05, 0.03, 0.25)
		sh.initial_velocity_min = 1.5
		sh.initial_velocity_max = 4.0
		sh.damping_min = 0.6
		sh.damping_max = 1.4
		sh.scale_amount_min = 0.6
		sh.scale_amount_max = 2.2
		var sc := Curve.new()
		sc.add_point(Vector2(0.0, 0.5))
		sc.add_point(Vector2(0.3, 1.0))
		sc.add_point(Vector2(1.0, 1.6))
		sh.scale_amount_curve = sc
		sh.mesh = Particles.soft_quad(0.16)
		sh.material_override = Particles.material(Color.WHITE, false)
		var g3 := Gradient.new()
		g3.set_color(0, Color(1, 1, 1, 0.85))
		g3.set_color(1, Color(0.9, 0.96, 1.0, 0.0))
		sh.color_ramp = g3
		Effects.natural_water(sh)
		sh.amount = 80
		sh.mesh = Particles.soft_quad(0.2)
		sh.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		sh.emission_box_extents = Vector3(0.06, 0.04, 0.3)
		add_child(sh)
		sheets.append(sh)
		# most of the sheet is single drops: thin streaks flying out in arcs
		var sd := sh.duplicate() as CPUParticles3D
		sd.amount = 220
		Effects.water_drops(sd, 0.12)
		sd.spread = 18.0
		add_child(sd)
		sheets.append(sd)


# (Dec 24) the door: its middle and half size on the side of the hull (z, y)
const DOOR_C := Vector2(-0.12, 0.08)
const DOOR_H := Vector2(0.30, 0.38)


## How far out the hull is at this height and length
static func hull_x(y: float, z: float) -> float:
	return 0.95 * sqrt(maxf(0.01, 1.0 - (y / 0.8) * (y / 0.8) - (z / 1.35) * (z / 1.35)))


## How far along a line of sight the hull is met (INF: not at all). A little larger than it is, so that
## the edge of the door still counts
func ray_hit(from: Vector3, dir: Vector3) -> float:
	var inv := model.global_transform.affine_inverse()
	var r := Vector3(1.02, 0.88, 1.40)
	var o := inv * from / r
	var d := (inv.basis * dir) / r
	var a := d.dot(d)
	var b := o.dot(d)
	var c := o.dot(o) - 1.0
	var q := b * b - a * c
	if c < 0.0:
		return 0.0
	if q < 0.0 or b > 0.0:
		return INF
	return (-b - sqrt(q)) / a


## A point of the door: d = direction from its middle, m = 0 middle .. 1 edge, off = in front of the hull
static func door_pt(sx: float, d: Vector2, m: float, off: float) -> Vector3:
	var q := d.normalized() * m / pow(pow(absf(d.normalized().x), 5.0) + pow(absf(d.normalized().y), 5.0), 0.2) if m > 0.001 else Vector2.ZERO
	var z := DOOR_C.x + q.x * DOOR_H.x
	var y := DOOR_C.y + q.y * DOOR_H.y
	var x := hull_x(y, z)
	var n := Vector3(x / 0.9025, y / 0.64, z / 1.8225).normalized()
	var p := Vector3(x, y, z) + n * off
	return Vector3(sx * p.x, p.y, p.z)


static func door_ring(sx: float, m: float, off: float, n := 40) -> Array:
	var o := []
	for i in n:
		o.append(door_pt(sx, Vector2.from_angle(TAU * i / n), m, off))
	return o


func _door_frame(k: Suit.Kit, sx: float) -> void:
	k.add(Suit.hose(door_ring(sx, 1.0, 0.0), 0.014, 6, 1.0, true), Suit.ORANGE, Suit.RUBBER)


## The glass of the canopy: only what stands out of the hull (the rest would hang in the cabin)
static func _canopy() -> ArrayMesh:
	var at := Transform3D(Basis.from_euler(Vector3(-0.35, 0, 0)) * Basis.from_scale(Vector3(0.63, 0.43, 0.6)), Vector3(0, 0.3, 0.72))
	var a := Suit.ball(1.0, 40, 22).get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var nb := at.basis.inverse().transposed()
	var out := PackedByteArray()
	for i in vs.size():
		vs[i] = at * vs[i]
		ns[i] = (nb * ns[i]).normalized()
		out.append(1 if (vs[i] / Vector3(0.95, 0.8, 1.35)).length() > 0.99 else 0)
	var id := PackedInt32Array()
	for i in range(0, ix.size(), 3):
		if out[ix[i]] + out[ix[i + 1]] + out[ix[i + 2]] > 0:
			id.append_array(PackedInt32Array([ix[i], ix[i + 1], ix[i + 2]]))
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_INDEX] = id
	a[Mesh.ARRAY_TEX_UV] = null
	a[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## A curved plate in the shape of the door; side = 1 seen from outside, -1 from inside
static func _plate(sx: float, m0: float, off: float, side: float) -> ArrayMesh:
	const N := 14
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var id := PackedInt32Array()
	for j in N + 1:
		for i in N + 1:
			var v := Vector2(i * 2.0 / N - 1.0, j * 2.0 / N - 1.0)
			var p := door_pt(sx, v, maxf(absf(v.x), absf(v.y)) * m0, off)
			vs.append(p)
			ns.append(Vector3(p.x / 0.9025, p.y / 0.64, p.z / 1.8225).normalized() * side)
	for j in N:
		for i in N:
			var c := j * (N + 1) + i
			id.append_array(PackedInt32Array([c, c + 1, c + N + 1, c + 1, c + N + 2, c + N + 1]))
	return Suit._plain(vs, ns, id)


## The leaf of the door: it follows the curve of the hull. Outside a round window, a handle and the dark
## belt; inside padding, a frame, the lever and a strap. o = where its hinge is
func _door_kit(k: Suit.Kit, sx: float, o: Vector3) -> void:
	var t := Suit.at(-o)
	k.add(_plate(sx, 0.97, 0.018, 1.0), Suit.HARD.darkened(0.03), Suit.SHELL, t)
	k.add(Suit.hose(door_ring(sx, 0.955, 0.006), 0.017, 8, 1.0, true), Suit.HARD.darkened(0.03), Suit.SHELL, t)
	if sx > 0.0:
		_door_frame(k, sx)
	else:
		k.add(_plate(sx, 0.95, -0.020, -1.0), Color("#8d8b82"), Suit.FABRIC, t)
		k.add(Suit.hose(door_ring(sx, 0.94, -0.018), 0.012, 8, 1.0, true), Suit.DARK, Suit.RUBBER, t)
		k.add(Suit.hose(door_ring(sx, 0.80, -0.022), 0.006, 6, 1.0, true), Suit.GREY, Suit.METAL, t)
		# (the window lies in the curve of the door, so it leans a little)
		var wi := Suit.at(Vector3(sx * 0.900, 0.163, -0.12) - o, Vector3(0, 0, sx * (PI * 0.5 + 0.25)))
		k.add(Suit.turned([Vector2(0.112, 0.022), Vector2(0.142, 0.020), Vector2(0.150, 0.006), Vector2(0.150, -0.02)], 28), Suit.GOLD, Suit.METAL, wi)
		k.add(Suit.turned([Vector2(0.001, 0.012), Vector2(0.118, 0.012), Vector2(0.118, -0.01)], 28), Color("#d9b06a"), Suit.GLOW, wi)
		# the lever and a strap to pull it shut
		k.add(Suit.turned([Vector2(0.001, 0.02), Vector2(0.026, 0.018), Vector2(0.03, 0.0), Vector2(0.001, -0.01)], 16), Suit.GREY, Suit.METAL, Suit.at(Vector3(sx * 0.905, -0.08, -0.27) - o, Vector3(0, 0, sx * PI * 0.5)))
		k.add(Suit.hose([Vector3(sx * 0.892, -0.08, -0.27), Vector3(sx * 0.870, -0.08, -0.25), Vector3(sx * 0.866, -0.085, -0.13)], 0.011, 8), Suit.ORANGE, Suit.SHELL, t)
		k.add(Suit.hose([Vector3(sx * 0.898, -0.17, -0.02), Vector3(sx * 0.845, -0.20, -0.12), Vector3(sx * 0.898, -0.17, -0.22)], 0.010, 6, 0.4), Color("#7a3326"), Suit.FABRIC, t)
	var belt := []
	for i in 9:
		var bz := DOOR_C.x + lerpf(-0.93, 0.93, i / 8.0) * DOOR_H.x
		belt.append(Vector3(sx * (hull_x(-0.17, bz) + 0.022), -0.17, bz))
	k.add(Suit.hose(belt, 0.026, 8), Suit.DARK, Suit.RUBBER, t)
	k.add(Suit.turned([Vector2(0.115, 0.03), Vector2(0.15, 0.028), Vector2(0.158, 0.012), Vector2(0.158, -0.02)], 26), Suit.GOLD, Suit.METAL, Suit.at(Vector3(sx * 0.938, 0.17, -0.12) - o, Vector3(0, 0, -sx * PI * 0.5)))
	k.add(Suit.rbox(Vector3(0.018, 0.02, 0.07), 0.012), Suit.ORANGE, Suit.SHELL, Suit.at(Vector3(sx * 0.975, -0.075, 0.04 if sx > 0.0 else -0.28) - o))


## The skin of the hull: like your suit - but while the door is open, there really is a hole
static func _hull_shader() -> Shader:
	var c := Suit.SHADER.replace("varying vec3 lp;", "uniform float open_k = 0.0;\nvarying vec3 lp;")
	return ShaderStore.of(c.replace("void fragment() {\n", "void fragment() {\n	if (open_k > 0.5 && lp.x < -0.5) {\n		vec2 dq = abs((lp.zy - vec2(%f, %f)) / vec2(%f, %f));\n		if (pow(pow(dq.x, 5.0) + pow(dq.y, 5.0), 0.2) < 1.0) { discard; }\n	}\n" % [DOOR_C.x, DOOR_C.y, DOOR_H.x, DOOR_H.y]))


func _hull_kit() -> Suit.Kit:
	var k := Suit.Kit.new()
	var W := Suit.HARD.darkened(0.06)
	var O := Suit.ORANGE
	var D := Suit.DARK
	var G := Suit.GREY
	var R := Vector3(0.95, 0.8, 1.35)
	# body: white above, grey belly, a dark joint between them
	k.add(Suit.ball(1.0, 48, 28), W, Suit.HULL, Suit.at(Vector3.ZERO, Vector3.ZERO, R))
	k.add(Suit.ball(1.0, 40, 20), O, Suit.HULL, Suit.at(Vector3(0, -0.13, 0), Vector3.ZERO, Vector3(0.93, 0.70, 1.32)))
	# (the belt stops at the doors, their leaves carry it on)
	var e0 := asin((DOOR_C.x + DOOR_H.x * 0.99) / 1.335)
	var e1 := asin((DOOR_C.x - DOOR_H.x * 0.99) / 1.335)
	for arc: Array in [[e0, PI - e0], [PI - e1, TAU + e1]]:
		for q0: Array in [[0.945, 1.335, 0.0, 0.05, D, Suit.RUBBER, 10], [0.985, 1.385, 0.035, 0.012, Suit.GOLD, Suit.METAL, 6], [0.985, 1.385, -0.035, 0.012, Suit.GOLD, Suit.METAL, 6]]:
			var eq := []
			for i in 33:
				var a := lerpf(float(arc[0]), float(arc[1]), i / 32.0)
				eq.append(Vector3(cos(a) * float(q0[0]), -0.17 + float(q0[2]), sin(a) * float(q0[1])))
			k.add(Suit.hose(eq, q0[3], q0[6]), q0[4], q0[5])
	# ribs across the hull: panel seams and the orange band
	for e: Array in [[0.32, 0.007, D, 1.0], [-0.42, 0.007, D, 1.0], [-0.98, 0.007, D, 1.0], [-0.56, 0.055, O, 0.16], [-0.84, 0.03, Retro.RED, 0.2]]:
		var z := float(e[0])
		var q := sqrt(1.0 - (z / R.z) * (z / R.z))
		var rib := []
		for i in 31:
			var a := lerpf(-0.18, PI + 0.18, i / 30.0)
			rib.append(Vector3(cos(a) * R.x * q * 1.002, sin(a) * R.y * q * 1.002, z))
		k.add(Suit.hose(rib, e[1], 8, e[3]), e[2], Suit.SHELL)
	# seam along the back
	var sp := []
	for i in 21:
		var a := lerpf(0.95, PI - 0.25, i / 20.0)
		sp.append(Vector3(0, sin(a) * R.y * 1.002, cos(a) * R.z * 1.002))
	k.add(Suit.hose(sp, 0.007, 6), D, Suit.SHELL)
	# frame of the canopy
	var b := Basis.from_euler(Vector3(-0.35, 0, 0))
	var fr := []
	var fr2 := []
	for i in 56:
		# where the glass comes out of the hull: found by walking over the glass from its middle
		var a := TAU * i / 56.0
		var last := Vector3.ZERO
		for st in 90:
			var th := st * PI / 90.0
			var gp := Vector3(cos(a) * sin(th) * 0.63, sin(a) * sin(th) * 0.43, cos(th) * 0.6)
			var p := Vector3(0, 0.3, 0.72) + b * gp
			last = p
			if (p / R).length() < 1.0:
				break
		fr.append(last * 1.004)
		var out := (last / R / R).normalized()
		var mid := (last - (Vector3(0, 0.3, 0.72) + b * Vector3(0, 0, 0.4)))
		fr2.append((last + (mid - out * mid.dot(out)).normalized() * 0.055) / (last / R).length() * 1.002)
	k.add(Suit.hose(fr, 0.034, 10, 1.0, true), D, Suit.RUBBER)
	k.add(Suit.hose(fr2, 0.024, 8, 0.7, true), O, Suit.SHELL)
	k.add(Suit.hose([Vector3(0, 0.3, 0.72) + b * Vector3(0, 0.432, 0.02), Vector3(0, 0.3, 0.72) + b * Vector3(0, 0.31, 0.42), Vector3(0, 0.3, 0.72) + b * Vector3(0, 0.05, 0.602)], 0.017, 8), D, Suit.RUBBER)
	for sx: float in [-1.0, 1.0]:
		if sx > 0.0:
			_door_kit(k, sx, Vector3.ZERO)
		else:
			# the door you use: its leaf is a part of its own, the hole behind it is real (_hull_shader)
			_door_frame(k, sx)
		for i in 2:
			k.add(Suit.hose([Vector3(sx * (0.79 - i * 0.16), -0.47 - i * 0.15, -0.25), Vector3(sx * (0.92 - i * 0.08), -0.50 - i * 0.15, -0.25), Vector3(sx * (0.92 - i * 0.08), -0.50 - i * 0.15, 0.01), Vector3(sx * (0.79 - i * 0.16), -0.47 - i * 0.15, 0.01)], 0.016, 8), G, Suit.METAL)
		# short wings with orange tips and a slot
		k.add(Suit.rbox(Vector3(0.42, 0.045, 0.30), 0.04, 3), W, Suit.SHELL, Suit.at(Vector3(sx * 1.16, -0.05, -0.56), Vector3(0, sx * 0.32, sx * 0.2)))
		k.add(Suit.rbox(Vector3(0.05, 0.052, 0.29), 0.04, 3), O, Suit.SHELL, Suit.at(Vector3(sx * 1.52, 0.022, -0.68), Vector3(0, sx * 0.32, sx * 0.2)))
		k.add(Suit.rbox(Vector3(0.30, 0.012, 0.012), 0.008), D, Suit.RUBBER, Suit.at(Vector3(sx * 1.14, -0.005, -0.42), Vector3(0, sx * 0.32, sx * 0.2)))
		# engines: cowling, bell, glowing throat
		var eb := Suit.at(Vector3(sx * 0.55, -0.15, -1.2), Vector3(-PI * 0.5, 0, 0))
		k.add(Suit.turned([Vector2(0.001, -0.45), Vector2(0.12, -0.42), Vector2(0.24, -0.34), Vector2(0.285, -0.18), Vector2(0.285, 0.06), Vector2(0.25, 0.14), Vector2(0.18, 0.15)], 28), W, Suit.SHELL, eb)
		k.add(Suit.turned([Vector2(0.288, -0.06), Vector2(0.296, -0.05), Vector2(0.296, 0.01), Vector2(0.288, 0.02)], 28), O, Suit.SHELL, eb)
		k.add(Suit.turned([Vector2(0.14, 0.12), Vector2(0.17, 0.2), Vector2(0.225, 0.36), Vector2(0.235, 0.42), Vector2(0.215, 0.42), Vector2(0.15, 0.2)], 28), G, Suit.METAL, eb)
		for i in 5:
			k.add(CMesh.ring(0.168 + i * 0.013, 0.186 + i * 0.013, 24), D, Suit.METAL, eb * Transform3D(Basis.IDENTITY, Vector3(0, 0.20 + i * 0.042, 0)))
		k.add(Suit.ball(0.11, 12, 8), Color("#d98a4a"), Suit.GLOW, eb * Suit.at(Vector3(0, 0.13, 0), Vector3.ZERO, Vector3(1, 0.4, 1)))
		k.add(Suit.hose([Vector3(sx * 0.42, 0.18, -1.02), Vector3(sx * 0.52, 0.16, -1.12), Vector3(sx * 0.56, 0.08, -1.2)], 0.035, 10), D, Suit.RUBBER)
		# lamps
		k.add(Suit.turned([Vector2(0.095, 0.075), Vector2(0.13, 0.06), Vector2(0.14, 0.02), Vector2(0.12, -0.1)], 22), W, Suit.SHELL, Suit.at(Vector3(sx * 0.42, -0.25, 1.22), Vector3(PI * 0.5, 0, 0)))
		k.add(Suit.turned([Vector2(0.09, 0.078), Vector2(0.10, 0.08), Vector2(0.104, 0.07)], 22), O, Suit.SHELL, Suit.at(Vector3(sx * 0.42, -0.25, 1.22), Vector3(PI * 0.5, 0, 0)))
		# small steering jets
		for zz: float in [0.62, -0.98]:
			var q2 := sqrt(1.0 - (zz / R.z) * (zz / R.z))
			var p := Vector3(sx * R.x * q2 * 0.80, R.y * q2 * 0.62, zz)
			k.add(Suit.rbox(Vector3(0.05, 0.04, 0.075), 0.022), G, Suit.SHELL, Suit.at(p, Vector3(0, 0, -sx * 0.75)))
			for d: float in [-0.04, 0.04]:
				k.add(Suit.turned([Vector2(0.012, 0.0), Vector2(0.028, 0.045), Vector2(0.022, 0.045), Vector2(0.008, 0.01)], 12), Suit.GOLD, Suit.METAL, Suit.at(p + Vector3(sx * 0.025, 0.03, d), Vector3(0, 0, -sx * 0.75)))
		# rails to hold on to
		k.add(Suit.hose([Vector3(sx * 0.62, 0.62, -0.10), Vector3(sx * 0.66, 0.70, -0.12), Vector3(sx * 0.66, 0.68, -0.36), Vector3(sx * 0.62, 0.60, -0.38)], 0.014, 8), Suit.GOLD, Suit.METAL)
		# round tanks with straps, and the pipes that lead from them to the front
		var tc := Vector3(sx * 0.42, 0.60, -0.70)
		k.add(Suit.ball(0.135, 22, 14), Retro.SLATE if sx > 0.0 else Retro.ORANGE, Suit.SHELL, Suit.at(tc))
		for e2: float in [-0.35, 0.35]:
			var st := []
			for i in 24:
				var a := TAU * i / 24.0
				st.append(tc + Vector3(cos(a) * 0.129, sin(a) * 0.129, e2 * 0.12))
			k.add(Suit.hose(st, 0.010, 6, 1.0, true), Suit.GREY, Suit.METAL)
		k.add(Suit.turned([Vector2(0.03, 0.12), Vector2(0.034, 0.15), Vector2(0.018, 0.155), Vector2(0.018, 0.18), Vector2(0.001, 0.182)], 14), Suit.GOLD, Suit.METAL, Suit.at(tc, Vector3(0, 0, -sx * 0.5)))
		for q3: Array in [[0.62, 0.017, G], [0.50, 0.012, Retro.RED]]:
			var pp := []
			for i in 15:
				var z2 := lerpf(-0.66, 0.30, i / 14.0)
				var qq := sqrt(1.0 - (z2 / R.z) * (z2 / R.z))
				var th := float(q3[0]) + 0.05 * sin(i * 0.8)
				pp.append(Vector3(sx * cos(th) * R.x * qq, sin(th) * R.y * qq, z2) * 1.018)
			k.add(Suit.hose(pp, q3[1], 8), q3[2], Suit.METAL if q3[2] == G else Suit.SHELL)
			for i: int in [2, 6, 10]:
				k.add(Suit.rbox(Vector3(0.026, 0.026, 0.014), 0.006, 2), D, Suit.SHELL, Suit.at(pp[i], Vector3(0, 0, sx * float(q3[0]))))
	# tail fin, vents, antenna, a luggage roll
	k.add(Suit.rbox(Vector3(0.035, 0.31, 0.24), 0.032, 3), W, Suit.SHELL, Suit.at(Vector3(0, 0.80, -0.80), Vector3(-0.42, 0, 0)))
	k.add(Suit.rbox(Vector3(0.039, 0.06, 0.235), 0.03, 3), O, Suit.SHELL, Suit.at(Vector3(0, 1.0, -0.89), Vector3(-0.42, 0, 0)))
	for i in 5:
		k.add(Suit.rbox(Vector3(0.10, 0.01, 0.014), 0.007), D, Suit.RUBBER, Suit.at(Vector3(0.24, 0.735 - i * 0.022, -0.28 - i * 0.055), Vector3(-0.35, 0, -0.25)))
	k.add(Suit.hose([Vector3(-0.30, 0.68, -0.40), Vector3(-0.31, 1.0, -0.44), Vector3(-0.33, 1.35, -0.52)], 0.009, 6), G, Suit.METAL)
	k.add(Suit.ball(0.024, 10, 6), Color("#c03a26"), Suit.GLOW, Suit.at(Vector3(-0.33, 1.36, -0.522)))
	k.add(Suit.turned([Vector2(0.02, 0.09), Vector2(0.10, 0.05), Vector2(0.15, 0.0), Vector2(0.10, 0.04), Vector2(0.02, 0.07)], 20), W, Suit.SHELL, Suit.at(Vector3(-0.36, 0.74, -0.08), Vector3(0.5, 0.4, 0.5)))
	return k
