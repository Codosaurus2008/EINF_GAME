class_name WaterSurface
extends Node3D
## The sea of an ocean planet, built for detail where you are and low cost elsewhere:
##  - a fine, round water patch that follows the camera (dense in the middle, coarser outwards):
##    real moving waves (5 layers with different sizes / speeds, driven by the wind and weather),
##    ring waves from splashes, wakes, swimming, animals and the capsule
##  - the rest of the sea is a simple sphere with the same colours but no moving geometry
##  - the depth of the water is known everywhere (a baked depth map of the whole planet plus a
##    sharper one around you): shallow water is clear and turquoise and shows the ground,
##    deep water is dark blue; waves get lower and break near the shore, foam lines the beach
## Ring waves: up to 24 at a time (position, start time, strength, size).

const RIPPLES := 24
const NEAR_TEX := 64            # sharper depth map around the camera (texels)
const NEAR_HALF := 40.0         # ... covering 80 x 80 m
const DEPTH_MIN := -4.0         # depth maps store -4 .. +20 m in 0 .. 1
const DEPTH_SPAN := 24.0

var world: SphereWorld
var near_mat: ShaderMaterial       # the water seen from above: solid colour (opaque)
var far_mat: ShaderMaterial
var near_under: ShaderMaterial     # second pass: the surface seen from below (partly see-through)
var far_under: ShaderMaterial
var patch: MeshInstance3D
var far: MeshInstance3D
var ripples := PackedVector4Array()       # x, y, z, start time
var ripple_p := PackedVector4Array()      # strength, size, -, -
var ripple_next := 0
# big waves from cannon shells hitting the sea: [position, start time], [height, speed]
const BLASTS := 4
var blasts := PackedVector4Array([Vector4(0, 0, 0, -100.0), Vector4(0, 0, 0, -100.0), Vector4(0, 0, 0, -100.0), Vector4(0, 0, 0, -100.0)])
var blast_p := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var blast_next := 0
# tsunamis: [origin on the calm sea, start time], [height, speed, crest width, -]
const TSUNAMIS := 2
# the tsunami's shape (the same numbers in the shader): it spreads out and loses height slowly
# (a real tsunami keeps its energy over long distances), and behind the steep front the sea
# stays high for a long time (~30 s) - long enough to run over a whole low island
const TSU_SPREAD := 140.0       # (also in WATER_BODY) distance (m) over which the height drops to ~70 %
const TSU_LONG := 20.0          # length of the high water behind the front (x the width; ~20 s)
const TSU_HOLD := 0.85          # how high the water stays behind the front
const TSU_BACK := 70.0          # where the wave ends behind the front (x the width)
## (Dec 2026) before the wave the sea draws back from the shore: a broad trough runs ahead of
## the front, out to TSU_AHEAD widths, TSU_DRAW of the wave's height deep (most in shallow water,
## so the beaches fall dry and the sea retreats before the wall comes in)
const TSU_AHEAD := 9.0
const TSU_DRAW := 0.45
var tsu := PackedVector4Array([Vector4(0, 0, 0, -100.0), Vector4(0, 0, 0, -100.0)])
var tsu_p := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])
var tsu_next := 0
var water_r := 100.0
# sharper depth map around the camera (rebuilt a little every frame when you have moved on)
var near_img: Image
var near_tex: ImageTexture
var near_job := -1              # rows done (-1 = idle)
var near_new_c := Vector3.ZERO
var near_new_t1 := Vector3.RIGHT
var near_new_t2 := Vector3.FORWARD
var near_c := Vector3.ZERO
var near_t1_cur := Vector3.RIGHT       # axes of the depth map that is in use
var near_t2_cur := Vector3.FORWARD
var sim: WaveSim = null
# the depth map of the whole planet is baked again once the planet is complete (at the start
# the land was not finished yet, so outside the sharp map around you the sea thought it was
# land and wasn't drawn)
var global_img: Image
var global_tex: ImageTexture
var global_row := 0             # rows re-baked (-1 = done)


func setup(w: SphereWorld) -> void:
	world = w
	water_r = w.water_radius()
	ExploreShaders.ensure_globals()      # (the sea reads the flood texture sw_flood*)
	for i in RIPPLES:
		ripples.append(Vector4(0, 0, 0, -100.0))
		ripple_p.append(Vector4.ZERO)
	var depth_tex := _bake_global()
	global_tex = depth_tex
	near_img = Image.create(NEAR_TEX, NEAR_TEX, false, Image.FORMAT_L8)
	near_img.fill(Color(1, 1, 1))
	near_tex = ImageTexture.create_from_image(near_img)
	var look := w.water_look()
	var common := {"deep": look[1], "shallow": look[0], "far_col": look[2], "sky_col": w.biome["sky_top"],
		"horizon_col": w.biome["sky_horizon"], "water_r": water_r, "depth_map": depth_tex,
		"near_depth": near_tex, "near_half": NEAR_HALF}
	near_mat = ShaderMaterial.new()
	near_mat.shader = Shader.new()
	near_mat.shader.code = "shader_type spatial;\n#define NEAR\n" + WATER_BODY
	far_mat = ShaderMaterial.new()
	far_mat.shader = Shader.new()
	far_mat.shader.code = "shader_type spatial;\n" + WATER_BODY
	near_under = ShaderMaterial.new()
	near_under.shader = Shader.new()
	near_under.shader.code = "shader_type spatial;\n#define NEAR\n#define UNDER\n" + WATER_BODY
	far_under = ShaderMaterial.new()
	far_under.shader = Shader.new()
	far_under.shader.code = "shader_type spatial;\n#define UNDER\n" + WATER_BODY
	near_mat.next_pass = near_under
	far_mat.next_pass = far_under
	for k: String in common:
		near_mat.set_shader_parameter(k, common[k])
		far_mat.set_shader_parameter(k, common[k])
		near_under.set_shader_parameter(k, common[k])
		far_under.set_shader_parameter(k, common[k])
	# the far sea: a plain sphere
	far = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = water_r
	sm.height = water_r * 2.0
	sm.radial_segments = 256
	sm.rings = 128
	far.mesh = sm
	far.material_override = far_mat
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	# the near patch: a disc of rings, dense in the middle
	patch = MeshInstance3D.new()
	patch.mesh = _disc(128, 256)
	_patch_tsu = _disc(180, 360, 1.7)     # (built now, behind the loading screen)
	patch.material_override = near_mat
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.extra_cull_margin = 40.0
	add_child(patch)
	# real wave physics around the camera (wave equation on the graphics card)
	sim = WaveSim.new()
	sim.name = "WaveSim"
	add_child(sim)
	sim.setup(w)


## Unit disc in the XZ plane: rings get further apart towards the edge (adaptive resolution)
func _disc(rings: int, segs: int, curve := 2.3) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	norms.append(Vector3.UP)
	for r in range(1, rings + 1):
		# (very dense under the camera: the small steep chop is real geometry there)
		var rr := pow(float(r) / rings, curve)
		for s in segs:
			var a := TAU * s / segs
			verts.append(Vector3(cos(a) * rr, 0.0, sin(a) * rr))
			norms.append(Vector3.UP)
	for s in segs:
		idx.append_array(PackedInt32Array([0, 1 + (s + 1) % segs, 1 + s]))
	for r in range(1, rings):
		var a0 := 1 + (r - 1) * segs
		var b0 := 1 + r * segs
		for s in segs:
			var s1 := (s + 1) % segs
			idx.append_array(PackedInt32Array([a0 + s, a0 + s1, b0 + s, a0 + s1, b0 + s1, b0 + s]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Water depth over the whole planet (longitude / latitude map, about 6 m per texel)
func _bake_global() -> ImageTexture:
	var wd := 192
	var ht := 96
	var img := Image.create(wd, ht, false, Image.FORMAT_L8)
	for y in ht:
		var lat := (0.5 - (y + 0.5) / ht) * PI
		for x in wd:
			var lon := ((x + 0.5) / wd - 0.5) * TAU
			var d := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var depth := world.terrain.sea_depth(d)
			img.set_pixel(x, y, Color(clampf((depth - DEPTH_MIN) / DEPTH_SPAN, 0.0, 1.0), 0, 0))
	global_img = img
	return ImageTexture.create_from_image(img)


## Bakes the whole-planet depth map again after loading, a little every frame (1.5 ms)
var global_col := 0
func _rebake_global() -> void:
	if global_row < 0 or global_img == null:
		return
	var wd := global_img.get_width()
	var ht := global_img.get_height()
	var t0 := Time.get_ticks_usec()
	while global_row < ht and Time.get_ticks_usec() - t0 < 1500:
		var y := global_row
		var lat := (0.5 - (y + 0.5) / ht) * PI
		var x := global_col
		var lon := ((x + 0.5) / wd - 0.5) * TAU
		var d := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
		var depth := world.terrain.sea_depth(d)
		global_img.set_pixel(x, y, Color(clampf((depth - DEPTH_MIN) / DEPTH_SPAN, 0.0, 1.0), 0, 0))
		global_col += 1
		if global_col >= wd:
			global_col = 0
			global_row += 1
	if global_row >= ht:
		global_row = -1
		global_tex.update(global_img)


## A ring wave at p. strength 0.05 .. 2.5, size = how wide the rings are (0.15 for a hand,
## 1 for the capsule, 3 for a crash)
func add_ripple(p: Vector3, strength: float, size := 1.0) -> void:
	# the physical waves: a push on the simulated surface (it spreads, interferes, reflects)
	if sim:
		sim.disturb(p, clampf(strength * 0.07, 0.006, 0.4), clampf(size * 0.6, 0.25, 3.0))
		# splashes leave a little foam where they hit
		if strength > 0.25:
			sim.add_foam(p, clampf(strength * 0.35, 0.05, 0.8), clampf(size * 0.5, 0.25, 2.5))
	var q := p.normalized() * water_r
	ripples[ripple_next] = Vector4(q.x, q.y, q.z, world.t)
	ripple_p[ripple_next] = Vector4(strength, clampf(size, 0.08, 4.0), 0.0, 0.0)
	ripple_next = (ripple_next + 1) % RIPPLES


## Something cuts through the water at p: push (m per step) for the simulated waves - moving
## with the capsule it draws the V-shaped wake - and white foam (0..1), size in metres
func wake(p: Vector3, push: float, foam: float, size: float) -> void:
	if sim == null:
		return
	if push > 0.0:
		sim.disturb(p, push, size, push >= 0.12)     # (only a hard hit makes a jet; a wake pushes every frame)
	if foam > 0.0:
		sim.add_foam(p, foam, size * 1.3)


## A shader value for the near water (both passes)
func _np(key: String, v: Variant) -> void:
	near_mat.set_shader_parameter(key, v)
	near_under.set_shader_parameter(key, v)


## A cannon shell explodes in the sea at p: it punches a hole into the water and sends out a
## big ring wave (height in metres at the start) that runs out over the sea, gets longer and
## lower as it travels, and rocks everything floating (the capsule, animals) as it passes.
func add_blast(p: Vector3, height: float) -> void:
	var q := p.normalized() * water_r
	blasts[blast_next] = Vector4(q.x, q.y, q.z, world.t)
	blast_p[blast_next] = Vector4(height, 6.5, 0.0, 0.0)
	blast_next = (blast_next + 1) % BLASTS
	if sim:
		sim.disturb(p, 0.8, 3.0)
		sim.add_foam(p, 1.0, 5.0)


## A tsunami starts at p: a long wave of `height` metres (at 40 m from the start) runs out
## over the whole sea at `speed` m/s. In front of it the sea draws back (a trough); it rises
## higher where the sea gets shallow (shoaling) and floods the land it reaches (FloodSim).
func add_tsunami(p: Vector3, height: float, speed := 11.0, width := 11.0) -> void:
	var q := p.normalized() * water_r
	tsu[tsu_next] = Vector4(q.x, q.y, q.z, world.t)
	tsu_p[tsu_next] = Vector4(height, speed, width, 0.0)
	tsu_next = (tsu_next + 1) % TSUNAMIS


## Distance (m) from p to the front of the nearest tsunami still coming towards it, and that
## wave's height there: [distance, height] (distance INF: none)
func tsunami_front(p: Vector3) -> Array:
	var best := INF
	var hgt := 0.0
	var u := p.normalized()
	for i in TSUNAMIS:
		if tsu[i].w < -50.0:
			continue
		var age := world.t - tsu[i].w
		if age < 0.0:
			continue
		var o := Vector3(tsu[i].x, tsu[i].y, tsu[i].z).normalized()
		var r := acos(clampf(u.dot(o), -1.0, 1.0)) * water_r
		var gap := r - age * tsu_p[i].y
		if gap > -tsu_p[i].z and gap < best:
			best = maxf(gap, 0.0)
			hgt = _tsu_amp(i, age * tsu_p[i].y, age, 20.0)
	return [best, hgt]


func tsunami_count() -> int:
	var n := 0
	for i in TSUNAMIS:
		if tsu[i].w > -50.0:
			n += 1
	return n


## Height the tsunamis add to the sea at p (the same as the shader draws); depth: sea depth
## there if known (for the shoaling)
func tsunami_height(p: Vector3, depth := INF) -> float:
	var sum := 0.0
	var u := p.normalized()
	for i in TSUNAMIS:
		if tsu[i].w < -50.0:
			continue
		var age := world.t - tsu[i].w
		if age < 0.0:
			continue
		var o := Vector3(tsu[i].x, tsu[i].y, tsu[i].z).normalized()
		var r := acos(clampf(u.dot(o), -1.0, 1.0)) * water_r
		var l := tsu_p[i].z
		var x := r - age * tsu_p[i].y
		if x > l * TSU_AHEAD or x < -l * TSU_BACK:
			continue
		if depth == INF:
			depth = world.terrain.sea_depth(u)
		sum += _tsu_amp(i, r, age, depth) * _tsu_prof(x, l, _tsu_shallow(depth))
	return sum


func _tsu_amp(i: int, r: float, age: float, depth: float) -> float:
	var a := tsu_p[i].x * sqrt(TSU_SPREAD / (TSU_SPREAD + r)) * exp(-age * tsu_p[i].y / 1650.0)
	return a * clampf(pow(10.0 / maxf(depth, 1.0), 0.25), 1.0, 1.8)


## How much the sea draws back at a place of this depth (shallow water near the shore: fully)
static func _tsu_shallow(depth: float) -> float:
	return 1.0 - 0.65 * smoothstep(3.0, 25.0, depth)


## The shape across the wave: a steep front with the sea drawn back ahead of it, a long back
static func _tsu_prof(x: float, l: float, shallow := 1.0) -> float:
	if x > 0.0:
		var a1 := x / (0.6 * l)
		var dd := smoothstep(0.3 * l, 1.6 * l, x) * (1.0 - smoothstep(4.5 * l, TSU_AHEAD * l, x))
		return exp(-a1 * a1) - TSU_DRAW * shallow * dd
	var a2 := x / (2.2 * l)
	var a3 := x / (TSU_LONG * l)
	return maxf(exp(-a2 * a2), TSU_HOLD * exp(-a3 * a3))


var _spray_t := 0.0
## White spray blown off the breaking crest of a tsunami where it is near the viewer
func _tsunami_spray(delta: float) -> void:
	_spray_t -= delta
	if _spray_t > 0.0 or tsunami_count() == 0:
		return
	_spray_t = 0.25
	var view := world.viewer
	if view.length() < 1.0:
		return
	var vu := view.normalized()
	for i in TSUNAMIS:
		if tsu[i].w < -50.0:
			continue
		var age := world.t - tsu[i].w
		var o := Vector3(tsu[i].x, tsu[i].y, tsu[i].z).normalized()
		var front := age * tsu_p[i].y
		var r_view := acos(clampf(vu.dot(o), -1.0, 1.0)) * water_r
		if absf(r_view - front) > 90.0 or front < 5.0:
			continue
		# points on the crest line, around the direction towards the viewer
		var toward := (vu - o * vu.dot(o)).normalized()
		var side := o.cross(toward).normalized()
		for k in 3:
			var a := randf_range(-0.5, 0.5) * 60.0 / maxf(front, 20.0)
			var dirc := (toward * cos(a) + side * sin(a)).normalized()
			var cp := o.rotated(o.cross(dirc).normalized(), front / water_r)
			var dep := world.terrain.sea_depth(cp)
			if dep < 0.5:
				continue
			var top := cp * (water_r + tsunami_height(cp * water_r, dep))
			Effects.spray(world, top, cp, dirc, clampf(tsu_p[i].x * 0.6, 0.6, 2.4))


## Is a tsunami still to reach the point p (or passing it) within `dist` metres of its front?
func tsunami_near(p: Vector3, dist: float) -> bool:
	var u := p.normalized()
	for i in TSUNAMIS:
		if tsu[i].w < -50.0:
			continue
		var o := Vector3(tsu[i].x, tsu[i].y, tsu[i].z).normalized()
		var r := acos(clampf(u.dot(o), -1.0, 1.0)) * water_r
		var front := (world.t - tsu[i].w) * tsu_p[i].y
		if r - front < dist and front - r < tsu_p[i].z * TSU_BACK + dist * 0.5:
			return true
	return false


## Seconds until the tsunami front reaches p (INF if none is coming)
func tsunami_eta(p: Vector3) -> float:
	var best := INF
	var u := p.normalized()
	for i in TSUNAMIS:
		if tsu[i].w < -50.0:
			continue
		var o := Vector3(tsu[i].x, tsu[i].y, tsu[i].z).normalized()
		var r := acos(clampf(u.dot(o), -1.0, 1.0)) * water_r
		var front := (world.t - tsu[i].w) * tsu_p[i].y
		if r > front:
			best = minf(best, (r - front) / tsu_p[i].y)
	return best


## Height of the blast waves at p (the same as the shader draws)
func blast_height(p: Vector3) -> float:
	var sum := 0.0
	var q := p.normalized() * water_r
	for i in BLASTS:
		var a := blast_p[i].x
		var age := world.t - blasts[i].w
		if a <= 0.0 or age < 0.0 or age > 25.0:
			continue
		var d := q.distance_to(Vector3(blasts[i].x, blasts[i].y, blasts[i].z))
		var x := d - age * blast_p[i].y
		var l := 3.5 + age * 0.35
		var k := TAU / (l * 2.2)
		var env := exp(-(x * x) / (l * l))
		var amp := a * exp(-age * 0.11) / sqrt(1.0 + d * 0.15)
		sum += cos(x * k) * env * amp - a * 1.3 * exp(-(d * d) / 9.0) * exp(-age * 1.6)
	return sum


## The simulated wave heights and foam the near sea uses (WaveSim calls this every step)
func set_sim(tex: Texture2D, foam: Texture2D, c: Vector3, a1: Vector3, a2: Vector3, size: float) -> void:
	_np("sim_tex", tex)
	_np("foam_tex", foam)
	_np("sim_c", c)
	_np("sim_t1", a1)
	_np("sim_t2", a2)
	_np("sim_size", size)
	_np("sim_on", 1.0)


func set_param(key: String, v: Variant) -> void:
	_np(key, v)
	far_mat.set_shader_parameter(key, v)
	far_under.set_shader_parameter(key, v)
	if key == "wave":
		wave_k = float(v)
	elif key == "chop":
		chop_k = float(v)


# ================================================================== the same waves on the CPU
## Exactly the waves the shader draws (same lengths, directions, heights, speeds, the same
## sideways Gerstner movement), so the capsule, swimmers, animals and floating things ride the
## waves you see.
## Gerstner waves: every bit of water moves in a circle as a wave passes (forward on the crest,
## back in the trough). That bunches the water up at the crests (sharp, narrow) and spreads it
## out in the troughs (wide, flat) - the shape of real sea waves. 10 wave trains from a long
## swell (62 m) down to small chop (1.1 m), spread around the wind direction; each runs at the
## speed of real deep-water waves (longer = faster: c = sqrt(g / k)).
var wave_k := 0.3
var chop_k := 0.0
const WIND := Vector3(1.0, 0.0, 0.3)
const LENS := [62.0, 39.0, 25.0, 16.0, 10.3, 6.6, 4.2, 2.7, 1.75, 1.12]
const ANGS := [0.05, 0.42, -0.36, 0.8, -0.7, 1.15, -1.05, 0.3, -1.45, 1.6]
const HS := [0.5, 0.4, 0.3, 0.2, 0.13, 0.085, 0.055, 0.034, 0.02, 0.012]


## The small wave trains (6.6 m .. 1.1 m) are made by the wind right here: there is always a
## light breeze, so they never go flat - even in calm weather the sea is covered in little waves
## (more in rain and storms). Their height doesn't shrink with the big swell.
func _wind_k(i: int) -> float:
	var base := 2.0 if i < 7 else 3.0
	return (base + chop_k * 1.2) / maxf(0.1 + wave_k * 1.1, 0.25) * 0.55


## How much the crests are pinched together (0 = round sine waves .. 1 = crests just breaking)
func steepness() -> float:
	return clampf(0.5 + wave_k * 0.35 + chop_k * 0.15, 0.0, 0.92)


## All wave trains at the calm-water point w: Vector4(sideways movement xyz, height)
func _gerstner(w: Vector3, up: Vector3, amp: float, open_sea: float, steep: float) -> Vector4:
	var wd := (WIND.normalized() - up * WIND.normalized().dot(up)).normalized()
	var sd := up.cross(wd)
	var h := 0.0
	var disp := Vector3.ZERO
	var now := world.t
	for i in 10:
		var dir: Vector3 = wd * cos(float(ANGS[i])) + sd * sin(float(ANGS[i]))
		var k := TAU / float(LENS[i])
		var om := sqrt(9.8 * k)
		var ph := w.dot(dir) * k - now * om + i * 1.93
		var a := float(HS[i]) * amp * (open_sea if i < 2 else 1.0) * (1.0 if i < 4 else _wind_k(i))
		var q := minf(steep / (k * maxf(a, 0.0001) * 10.0), 1.0)
		h += a * sin(ph)
		disp += dir * (q * a * cos(ph))
	return Vector4(disp.x, disp.y, disp.z, h)


## Height of the water surface above the calm sea level at p (metres; + = crest)
func wave_height(p: Vector3) -> float:
	var up := p.normalized()
	var w := up * water_r
	var depth := world.water_level - world.terrain.height(up)
	var shoal := clampf(depth / 3.0, 0.0, 1.0)
	var amp := (0.06 + wave_k * 0.95) * lerpf(0.06, 1.0, shoal)
	var open_sea := clampf(depth / 12.0, 0.0, 1.0)
	var steep := steepness() * shoal
	# the water at p came from a little further back (the waves move it in circles): find that
	# calm-water point in two steps, its wave height is the height at p
	var w0 := w
	for _it in 2:
		var g := _gerstner(w0, up, amp, open_sea, steep)
		var d := Vector3(g.x, g.y, g.z)
		d -= up * d.dot(up)
		w0 = w - d
	var th := tsunami_height(p, depth) if tsunami_count() > 0 else 0.0
	return _gerstner(w0, up, amp, open_sea, steep).w + blast_height(p) + th


## Point on the moving water surface above / below p
func surface_point(p: Vector3) -> Vector3:
	return p.normalized() * (water_r + wave_height(p))


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("water_surface", _pt)


var _patch_tsu: Mesh = null
var _patch_calm: Mesh = null


func _update_frame(delta: float) -> void:
	if world == null:
		return
	var cam := world.viewer
	if cam.length() < 1.0:
		return
	var up := cam.normalized()
	var alt := absf(cam.length() - water_r)
	# the fine patch lies under the camera; higher up it covers more
	var pr := clampf(45.0 + alt * 1.6, 45.0, 260.0)
	# a tsunami coming: the fine patch reaches far out, so the wall of water is drawn smooth and
	# steep all the way to the horizon (on the coarse far sea it was a row of pyramids)
	# (Dec 16) and a more even grid then: the 8 m wide front got only 3-5 m between vertices far
	# out, its crest was a jagged line; this one has ~1.5 m out to 100 m (only while a wave runs)
	if tsunami_count() > 0:
		pr = maxf(pr, 230.0)
		if _patch_tsu == null:
			_patch_tsu = _disc(180, 360, 1.7)
		if patch.mesh != _patch_tsu:
			_patch_calm = patch.mesh
			patch.mesh = _patch_tsu
	elif _patch_calm != null and patch.mesh != _patch_calm:
		patch.mesh = _patch_calm
	var c := up * water_r
	# (scaled along the patch's OWN axes: Basis.scaled() scales along the world axes, which squashed
	# the round patch into a narrow strip everywhere except at the poles - and the far sea leaves
	# a round hole for the patch, so outside the strip there was no water at all)
	patch.global_transform = Transform3D(SphereTerrain.surface_basis(up, 0.0) * Basis.from_scale(Vector3(pr, 1.0, pr)), c)
	set_param("now", world.t)
	_rebake_global()
	set_param("patch_c", c)
	set_param("patch_r", pr)
	_np("ripples", ripples)
	_np("ripple_p", ripple_p)
	_np("blasts", blasts)
	_np("blast_p", blast_p)
	_tsunami_spray(delta)
	# old tsunamis that have crossed the sea or died down are dropped
	for i in TSUNAMIS:
		if tsu[i].w > -50.0:
			var age := world.t - tsu[i].w
			if age * tsu_p[i].y > water_r * PI + tsu_p[i].z * TSU_BACK or tsu_p[i].x * exp(-age * tsu_p[i].y / 1650.0) < 0.05:
				tsu[i] = Vector4(0, 0, 0, -100.0)
	set_param("tsu", tsu)
	set_param("tsu_p", tsu_p)
	# the wind sets the waves' direction
	var wind_v := Vector3(1.0, 0.0, 0.3).normalized()
	if world.weather != null and world.weather.wind_dir.length() > 0.1:
		wind_v = world.weather.wind_dir.normalized()
	_np("wind_dir", wind_v)
	_near_depth(up)


## Re-bakes the sharp depth map when the camera has moved on (3 rows per frame)
func _near_depth(up: Vector3) -> void:
	if near_job < 0:
		if near_c == Vector3.ZERO or (up * water_r).distance_to(near_c) > NEAR_HALF * 0.35:
			near_new_c = up * water_r
			var b := SphereTerrain.surface_basis(up, 0.0)
			near_new_t1 = b.x
			near_new_t2 = b.z
			near_job = 0
		return
	for r in 3:
		var y := near_job
		if y >= NEAR_TEX:
			break
		for x in NEAR_TEX:
			var lp := near_new_c + near_new_t1 * ((x + 0.5) / NEAR_TEX - 0.5) * NEAR_HALF * 2.0 \
				+ near_new_t2 * ((y + 0.5) / NEAR_TEX - 0.5) * NEAR_HALF * 2.0
			var depth := world.terrain.sea_depth(lp.normalized())
			near_img.set_pixel(x, y, Color(clampf((depth - DEPTH_MIN) / DEPTH_SPAN, 0.0, 1.0), 0, 0))
		near_job += 1
	if near_job >= NEAR_TEX:
		near_job = -1
		near_c = near_new_c
		near_tex.update(near_img)
		set_param("near_c", near_new_c)
		set_param("near_t1", near_new_t1)
		set_param("near_t2", near_new_t2)
		near_t1_cur = near_new_t1
		near_t2_cur = near_new_t2
		set_param("near_on", 1.0)


## After a crater under water: the depth maps follow
func refresh_depth() -> void:
	near_c = Vector3.ZERO
	global_row = 0
	global_col = 0


const WATER_BODY := """
#ifdef UNDER
render_mode blend_mix, cull_disabled, depth_draw_never, world_vertex_coords, shadows_disabled, unshaded;
#else
render_mode blend_mix, cull_disabled, depth_draw_always, world_vertex_coords, shadows_disabled, unshaded, fog_disabled;
#endif
// (unshaded: the water shows exactly the colours below - the scene's lighting made it dark;
// the sun's glitter, the sky reflection and the light through the waves are added by hand)
// tsunami shape: the same numbers as WaterSurface.TSU_* (CPU)
const float TSU_SPREAD = 140.0;
const float TSU_LONG = 20.0;
const float TSU_HOLD = 0.85;
const float TSU_BACK = 70.0;
const float TSU_AHEAD = 9.0;
const float TSU_DRAW = 0.45;
uniform vec4 deep : source_color = vec4(0.03, 0.19, 0.31, 1.0);
uniform vec4 shallow : source_color = vec4(0.21, 0.79, 0.78, 1.0);
uniform vec4 sky_col : source_color = vec4(0.4, 0.6, 0.9, 1.0);
uniform vec4 horizon_col : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform vec4 far_col : source_color = vec4(0.16, 0.42, 0.6, 1.0);
uniform float wave = 0.3;
uniform float chop = 0.0;
uniform float rain = 0.0;
uniform float clarity = 0.7;
uniform float day = 1.0;
uniform float now = 0.0;
uniform float water_r = 100.0;
uniform vec3 wind_dir = vec3(1.0, 0.0, 0.3);
uniform vec3 patch_c = vec3(0.0);
uniform float patch_r = 50.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform sampler2D depth_map : filter_linear, repeat_enable;
uniform sampler2D near_depth : filter_linear, repeat_disable;
uniform vec3 near_c = vec3(0.0);
uniform vec3 near_t1 = vec3(1.0, 0.0, 0.0);
uniform vec3 near_t2 = vec3(0.0, 0.0, 1.0);
uniform float near_half = 40.0;
uniform float near_on = 0.0;
uniform vec4 ripples[24];
uniform vec4 ripple_p[24];
uniform vec4 blasts[4];
uniform vec4 blast_p[4];
uniform vec4 tsu[2];
uniform vec4 tsu_p[2];
uniform sampler2D sim_tex : filter_nearest, repeat_disable;
uniform sampler2D foam_tex : filter_nearest, repeat_disable;
uniform vec3 sim_c = vec3(0.0);
uniform vec3 sim_t1 = vec3(1.0, 0.0, 0.0);
uniform vec3 sim_t2 = vec3(0.0, 0.0, 1.0);
uniform float sim_size = 64.0;
uniform float sim_on = 0.0;

// ---- the simulated (physical) waves and foam around the camera, 16-bit packed pictures
float unpack16(vec2 c) {
	return (floor(c.x * 255.0 + 0.5) * 256.0 + floor(c.y * 255.0 + 0.5)) / 65535.0;
}
// smooth reading (4 texels by hand: packed values can't be filtered by the graphics card)
// which: 0 = height (metres), 1 = foam (0..1)
float sim_read(vec3 p, int which) {
	if (sim_on < 0.5) { return 0.0; }
	vec3 q = p - sim_c;
	vec2 uv = vec2(dot(q, sim_t1), dot(q, sim_t2)) / sim_size + 0.5;
	float edge = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
	if (edge <= 0.0) { return 0.0; }
	vec2 ts = vec2(textureSize(sim_tex, 0));
	vec2 f = uv * ts - 0.5;
	vec2 i = floor(f);
	vec2 fr = f - i;
	ivec2 i0 = ivec2(clamp(i, vec2(0.0), ts - 1.0));
	ivec2 i1 = ivec2(clamp(i + 1.0, vec2(0.0), ts - 1.0));
	float a; float b; float c; float d;
	if (which == 0) {
		a = unpack16(texelFetch(sim_tex, i0, 0).rg);
		b = unpack16(texelFetch(sim_tex, ivec2(i1.x, i0.y), 0).rg);
		c = unpack16(texelFetch(sim_tex, ivec2(i0.x, i1.y), 0).rg);
		d = unpack16(texelFetch(sim_tex, i1, 0).rg);
		a = (a - 0.5) * 2.0; b = (b - 0.5) * 2.0; c = (c - 0.5) * 2.0; d = (d - 0.5) * 2.0;
	} else {
		a = unpack16(texelFetch(foam_tex, i0, 0).rg);
		b = unpack16(texelFetch(foam_tex, ivec2(i1.x, i0.y), 0).rg);
		c = unpack16(texelFetch(foam_tex, ivec2(i0.x, i1.y), 0).rg);
		d = unpack16(texelFetch(foam_tex, i1, 0).rg);
	}
	return mix(mix(a, b, fr.x), mix(c, d, fr.x), fr.y) * smoothstep(0.0, 0.08, edge);
}
float sim_h(vec3 p) { return sim_read(p, 0); }
float sim_foam(vec3 p) { return sim_read(p, 1); }

// ---- flood water on the land: the SAME water as the sea. FloodSim works out how the water runs
// over the real ground (a grid of 4 m cells round the player) and writes its surface into a
// texture; the sea surface follows it: where the land is flooded the sea simply stands higher
// there, with the same waves, colours and foam, and the ground hides whatever is below it, so
// the waterline is exactly where the water surface meets the terrain (smooth).
global uniform sampler2D sw_flood : filter_linear, repeat_disable;
global uniform sampler2D sw_flood_prev : filter_linear, repeat_disable;
global uniform vec3 sw_flood_c;
global uniform vec3 sw_flood_t1;
global uniform vec3 sw_flood_t2;
global uniform vec4 sw_flood_k;
// x: how high the flood surface stands above the calm sea, y: water depth there (negative =
// above the water), z: how much of the flood applies here (0 = none), w: current speed
vec4 flood_w(vec3 p) {
	if (sw_flood_k.y < 0.5) { return vec4(0.0, -9.0, 0.0, 0.0); }
	vec3 q = normalize(p) * sw_flood_k.z - sw_flood_c;
	vec2 uv = vec2(dot(q, sw_flood_t1), dot(q, sw_flood_t2)) / sw_flood_k.x + 0.5;
	float edge = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
	if (edge <= 0.0) { return vec4(0.0, -9.0, 0.0, 0.0); }
	// (the flood steps every few frames: blended from the last step to this one, so the water
	// runs over the land smoothly instead of jumping cell by cell)
	vec4 f = mix(texture(sw_flood_prev, uv), texture(sw_flood, uv), sw_flood_k.w);
	float pres = smoothstep(-1.5, -0.95, f.g) * smoothstep(0.0, 0.05, edge);
	return vec4(sw_flood_k.z + f.r - water_r, f.g, pres, length(f.ba));
}

varying vec3 wp;      // calm-water point (the waves are computed from it)
varying vec3 wpd;     // where that water is now (moved sideways by the waves)

float depth_at(vec3 p) {
	vec3 d = normalize(p);
	vec2 uv = vec2(atan(d.z, d.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / 3.14159265);
	float dg = texture(depth_map, uv).r * 24.0 - 4.0;
	if (near_on > 0.5) {
		vec3 q = p - near_c;
		vec2 lc = vec2(dot(q, near_t1), dot(q, near_t2)) / (near_half * 2.0) + 0.5;
		float edge = min(min(lc.x, lc.y), min(1.0 - lc.x, 1.0 - lc.y));
		if (edge > 0.0) {
			float dn = texture(near_depth, lc).r * 24.0 - 4.0;
			dg = mix(dg, dn, smoothstep(0.0, 0.08, edge));
		}
	}
	return dg;
}

// (see WaterSurface._wind_k: the small waves made by the light wind never go flat)
float wind_k_s(int i) {
	float base = i < 7 ? 2.0 : 3.0;
	return (base + chop * 1.2) / max(0.1 + wave * 1.1, 0.25) * 0.55;
}

float steep_k() { return clamp(0.5 + wave * 0.35 + chop * 0.15, 0.0, 0.92); }

// 10 Gerstner wave trains (the same as WaterSurface.wave_height on the CPU): every bit of water
// moves in a circle, so crests are sharp and narrow and troughs wide and flat. Returns the
// height; disp = sideways movement, slope = the tilt of the surface, pinch = how much the water
// is bunched together (small on sharp crests: foam and light there).
float gerstner(vec3 p, vec3 up, float amp, float open_sea, float steep, out vec3 disp, out vec3 slope, out float pinch) {
	vec3 wd = normalize(wind_dir - up * dot(wind_dir, up));
	vec3 sd = cross(up, wd);
	float lens[10] = float[10](62.0, 39.0, 25.0, 16.0, 10.3, 6.6, 4.2, 2.7, 1.75, 1.12);
	float angs[10] = float[10](0.05, 0.42, -0.36, 0.8, -0.7, 1.15, -1.05, 0.3, -1.45, 1.6);
	float hs[10] = float[10](0.5, 0.4, 0.3, 0.2, 0.13, 0.085, 0.055, 0.034, 0.02, 0.012);
	float h = 0.0;
	disp = vec3(0.0);
	slope = vec3(0.0);
	pinch = 1.0;
	for (int i = 0; i < 10; i++) {
		vec3 dir = wd * cos(angs[i]) + sd * sin(angs[i]);
		float k = 6.2831853 / lens[i];
		float om = sqrt(9.8 * k);
		float ph = dot(p, dir) * k - now * om + float(i) * 1.93;
		float a = hs[i] * amp * (i < 2 ? open_sea : 1.0) * (i < 4 ? 1.0 : wind_k_s(i));
		float q = min(steep / (k * max(a, 0.0001) * 10.0), 1.0);
		float s = sin(ph);
		float c = cos(ph);
		h += a * s;
		disp += dir * (q * a * c);
		slope += dir * (k * a * c);
		pinch -= q * k * a * s;
	}
	return h;
}

// the shape across a tsunami (the same as WaterSurface._tsu_prof): the sea drawn back ahead,
// a steep front, a long high back
float tsu_prof(float x, float l, float sh) {
	if (x > 0.0) {
		float a1 = x / (0.6 * l);
		float dd = smoothstep(0.3 * l, 1.6 * l, x) * (1.0 - smoothstep(4.5 * l, TSU_AHEAD * l, x));
		return exp(-a1 * a1) - TSU_DRAW * sh * dd;
	}
	float a2 = x / (2.2 * l);
	float a3 = x / (TSU_LONG * l);
	return max(exp(-a2 * a2), TSU_HOLD * exp(-a3 * a3));
}

// tsunamis (the same as WaterSurface.tsunami_height): adds their slope to grad, foam on the
// breaking front
float tsunami(vec3 p, float depth, inout vec3 grad, inout float foam) {
	float sum = 0.0;
	vec3 u = normalize(p);
	for (int i = 0; i < 2; i++) {
		if (tsu[i].w < -50.0) { continue; }
		float age = now - tsu[i].w;
		if (age < 0.0) { continue; }
		vec3 o = normalize(tsu[i].xyz);
		float cs = clamp(dot(u, o), -1.0, 1.0);
		float r = acos(cs) * water_r;
		float l = tsu_p[i].z;
		float x = r - age * tsu_p[i].y;
		if (x > l * TSU_AHEAD || x < -l * TSU_BACK) { continue; }
		float a = tsu_p[i].x * sqrt(TSU_SPREAD / (TSU_SPREAD + r)) * exp(-age * tsu_p[i].y / 1650.0);
		a *= clamp(pow(10.0 / max(depth, 1.0), 0.25), 1.0, 1.8);
		float sh = 1.0 - 0.65 * smoothstep(3.0, 25.0, depth);
		float prof = tsu_prof(x, l, sh);
		float dprof = (tsu_prof(x + 0.4, l, sh) - tsu_prof(x - 0.4, l, sh)) / 0.8;
		sum += a * prof;
		vec3 radial = u - o * cs;
		radial = length(radial) > 1e-5 ? normalize(radial) : vec3(0.0);
		grad += radial * a * dprof;
		foam += clamp(-a * dprof * 2.2 - 0.15, 0.0, 1.0) * smoothstep(0.3, 1.0, a) * (1.0 - smoothstep(0.2 * l, 0.8 * l, x));
	}
	return sum;
}

float tk_foam(float d) { return 1.0 - smoothstep(60.0, 220.0, d) * 0.6; }

// ring waves from splashes; adds their slope to grad, returns height
// big ring waves from cannon shells hitting the sea (the same as WaterSurface.blast_height):
// a hole punched into the water that fills up, and a big wave running out that grows longer
// and lower; foam on its crest and where the shell hit
float blast_waves(vec3 p, inout vec3 grad, inout float foam) {
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		float a = blast_p[i].x;
		float age = now - blasts[i].w;
		if (a <= 0.0 || age < 0.0 || age > 25.0) { continue; }
		vec3 dv = p - blasts[i].xyz;
		float d = length(dv);
		float x = d - age * blast_p[i].y;
		float l = 3.5 + age * 0.35;
		float k = 6.2831853 / (l * 2.2);
		float env = exp(-(x * x) / (l * l));
		float amp = a * exp(-age * 0.11) / sqrt(1.0 + d * 0.15);
		float hole_k = a * 1.3 * exp(-age * 1.6);
		float hole = exp(-(d * d) / 9.0);
		sum += cos(x * k) * env * amp - hole_k * hole;
		float dh = (-sin(x * k) * k * env - cos(x * k) * env * 2.0 * x / (l * l)) * amp + hole_k * hole * 2.0 * d / 9.0;
		grad += (dv / max(d, 0.001)) * dh;
		foam += env * smoothstep(0.4, 1.0, cos(x * k)) * clamp(amp * 0.8, 0.0, 1.0) + hole * exp(-age * 0.7);
	}
	return sum;
}

float rings(vec3 p, inout vec3 grad, out float foam) {
	float sum = 0.0;
	foam = 0.0;
	for (int i = 0; i < 24; i++) {
		vec4 rp = ripple_p[i];
		float age = now - ripples[i].w;
		if (rp.x <= 0.0 || age < 0.0 || age > 7.0) { continue; }
		vec3 dv = p - ripples[i].xyz;
		float d = length(dv);
		float sz = rp.y;
		float front = age * 1.6 * sqrt(sz);
		float k = d - front;
		if (abs(k) > sz * 2.5) { continue; }
		float fade = rp.x * exp(-age * 0.3) / (1.0 + d * 0.5 / sz);
		float w = 7.0 / sz;
		float env = exp(-abs(k) * 2.2 / sz);
		sum += sin(k * w) * env * fade * sz * 0.12;
		grad += (dv / max(d, 0.001)) * cos(k * w) * w * env * fade * sz * 0.12;
		foam += env * fade * smoothstep(0.6, 0.0, age);
	}
	return sum;
}

// small value noise (for breaking the foam up into lacy patches and streaks)
float hash2(vec2 p) { uvec2 q = uvec2(ivec2(round(p))); uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u); h = (h ^ (h >> 16u)) * 2246822519u; h = h ^ (h >> 13u); return float(h & 16777215u) / 16777215.0; }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// small wind wavelets of wavelength lam: 7 short wave trains in widely spread directions
// round the wind (crossing each other they make the choppy, broken pattern of a real sea, like a
// normal map) plus a drifting noise, as a slope (for the normal); the same strength at every size
vec3 wavelets(vec3 p, vec3 wdir, vec3 sdir, float lam) {
	vec3 sl = vec3(0.0);
	vec2 q = vec2(dot(p, wdir), dot(p, sdir));
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float ang = (fi - 2.0) * 0.55 + 0.35 * sin(fi * 7.13 + 1.7);
		vec2 d2 = vec2(cos(ang), sin(ang));
		float lm = lam * (0.62 + 0.13 * fi);
		float k = 6.2831853 / lm;
		float ph = dot(q, d2) * k - now * sqrt(9.8 * k) * 0.6 + fi * 2.37 + sin(fi * 3.1) * 4.0;
		// steep, narrow crests ((0.5 + 0.5 sin)^2.4): the slope bunches up on the crest flanks
		float bb = 0.5 + 0.5 * sin(ph);
		float c = 1.2 * pow(bb, 1.4) * cos(ph);
		sl += (wdir * d2.x + sdir * d2.y) * c * 0.26;
	}
	vec2 nq2 = q / lam;
	float n1 = vnoise(nq2 * 1.3 + vec2(now * 0.45, now * 0.25));
	float n2 = vnoise(nq2 * 1.3 + vec2(13.7 - now * 0.3, 4.1 + now * 0.4));
	sl += (wdir * (n1 - 0.5) + sdir * (n2 - 0.5)) * 0.6;
	return sl;
}

// The small CHOP that really lifts the surface (geometry close by, the same shape in the lighting
// further away): 6 wave trains 0.55 - 2.2 m long in many directions, each with narrow pointed
// crests and wide troughs (b^3 profile), about 1 : 12 height to length - steep, clearly peaked
// water even in calm weather. The fronts are bent by a slow warp and the chop is stronger in
// some patches. min_lam: wave trains shorter than this fade out (too fine for the triangles /
// pixels there). Returns the height; grad = its slope (world, along the surface).
float sharp_chop(vec3 p, vec3 up, float k_amp, float min_lam, out vec3 grad) {
	vec3 wd = normalize(wind_dir - up * dot(wind_dir, up));
	vec3 sd = cross(up, wd);
	vec2 q = vec2(dot(p, wd), dot(p, sd));
	vec2 warp = vec2(vnoise(q * 0.31 + vec2(now * 0.15, 1.3)), vnoise(q * 0.31 + vec2(7.7, -now * 0.12))) - 0.5;
	float patch_k = 0.55 + 0.9 * vnoise(q * 0.06 + vec2(now * 0.04, 5.1));
	float h = 0.0;
	vec2 g = vec2(0.0);
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float lam = 0.22 * pow(1.32, fi) * (0.85 + 0.3 * fract(sin(fi * 17.3) * 9123.1));
		float wv = smoothstep(min_lam, min_lam * 1.6, lam);
		if (wv <= 0.0) { continue; }
		float ang = (fract(sin(fi * 91.7 + 3.1) * 43758.5453) - 0.5) * 3.0;
		vec2 d2 = vec2(cos(ang), sin(ang));
		float k = 6.2831853 / lam;
		float ph = dot(q, d2) * k - now * sqrt(9.8 * k) + fi * 1.71 + dot(warp, vec2(d2.y, -d2.x)) * 4.0;
		float b = 0.5 + 0.5 * sin(ph);
		float a = lam * 0.035 * (0.75 + 0.5 * sin(fi * 3.7 + 1.0)) * wv;
		h += a * (b * b * b - 0.3125);
		g += d2 * (a * 3.0 * b * b * 0.5 * cos(ph) * k);
	}
	h *= patch_k * k_amp;
	g *= patch_k * k_amp;
	grad = wd * g.x + sd * g.y;
	return h;
}

// Steep, irregular ripples of wavelength ~lam: n wave trains in many directions (also across the
// wind), each with narrow, steep crests ((0.5 + 0.5 sin)^sharp), their fronts bent by a slow
// warp (no straight, repeating lines) and stronger in some patches than in others.
// Returns the slope (world, along the surface); energy: how rough the surface is here.
vec3 steep_ripples(vec3 p, vec3 wdir, vec3 sdir, float lam, float sharp, int n, float seed, out float energy, out float crest) {
	vec2 q = vec2(dot(p, wdir), dot(p, sdir));
	vec2 wq = q / lam;
	vec2 warp = vec2(vnoise(wq * 0.23 + vec2(now * 0.21, seed)), vnoise(wq * 0.23 + vec2(seed * 1.7 + 9.1, -now * 0.17))) - 0.5;
	float patch_k = 0.45 + 1.1 * vnoise(wq * 0.045 + vec2(seed * 3.1 + now * 0.05, 2.3));
	vec2 sl = vec2(0.0);
	energy = 0.0;
	crest = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= n) { break; }
		float fi = float(i) + seed;
		float ang = (fract(sin(fi * 12.9898) * 43758.5453) - 0.5) * 3.4;
		vec2 d2 = vec2(cos(ang), sin(ang));
		float lm = lam * (0.7 + 0.6 * fract(sin(fi * 78.233) * 12543.1));
		float k = 6.2831853 / lm;
		float om = sqrt(9.8 * k + 0.000074 * k * k * k);     // capillary-gravity waves
		float ph = dot(q, d2) * k - now * om + fi * 2.37 + dot(warp, vec2(d2.y, -d2.x)) * 6.0;
		float b = 0.5 + 0.5 * sin(ph);
		float dh = sharp * pow(b, sharp - 1.0) * 0.5 * cos(ph);
		float a = (0.8 + 0.5 * sin(fi * 5.1)) / float(n) * 1.6;
		sl += d2 * dh * a;
		energy += abs(dh) * a;
		crest += (pow(b, sharp) - 0.3) * a;
	}
	sl *= patch_k;
	energy *= patch_k;
	crest *= patch_k;
	return wdir * sl.x + sdir * sl.y;
}

// the sun's glitter: each little ripple face is a tiny mirror, tilted a few degrees at random and
// rocking as the ripples pass. Only the faces that happen to point the sun at you light up, for a
// moment, as one small dot: a field of sparkles around ONE fixed place (where the calm sea would
// mirror the sun) instead of one sun image that slides over the water with every wave.
float glitter_cells(vec2 q, float cs, vec3 n0, vec3 wdir, vec3 sdir, vec3 V, vec3 L, float sig, float acc) {
	vec2 c = q / cs;
	vec2 id = floor(c);
	vec2 f = fract(c);
	// (a hash without sin(): sin of the big cell numbers far from the planet's middle is
	// imprecise on some graphics chips and gave every cell the same face - no sparkles at all)
	vec2 hid = mod(id, 2048.0);
	vec4 p4 = fract(vec4(hid.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	p4 += dot(p4, p4.wzxy + 33.33);
	vec4 hh = fract((p4.xxyz + p4.yzzw) * p4.zywx);
	float h1 = hh.x;
	float h2 = hh.y;
	float h3 = hh.z;
	float h4 = hh.w;
	// the face's tilt: anywhere inside a small cone, and it slowly turns (the ripples move on)
	float a = h2 * 6.2831853 + now * (0.08 + 0.14 * h3) * (h4 > 0.5 ? 1.0 : -1.0);
	vec2 t = vec2(cos(a), sin(a)) * h1 * sig * 1.8;   // (more faces near the middle: denser there)
	vec3 nf = normalize(n0 + wdir * t.x + sdir * t.y);
	float d = dot(reflect(-V, nf), L);
	float spark = exp(-(1.0 - d) / (acc * acc * 0.5));
	// one small dot per face, off-centre in its cell (no grid of squares)
	vec2 ctr = vec2(0.28) + 0.44 * vec2(h3, h4);
	float m = 1.0 - smoothstep(0.16, 0.36, length(f - ctr));
	return spark * m;
}

void vertex() {
	vec3 w = normalize(VERTEX) * water_r;
	vec3 up = normalize(w);
	wp = w;
	vec4 fw = flood_w(w);
#ifdef NEAR
	float sdepth = depth_at(w);
	// (on flooded land the water depth is the flood's)
	float wdepth = mix(sdepth, max(sdepth, fw.y), fw.z);
	// waves are lower (and rounder) in shallow water and stop at the beach
	float shoal = clamp(wdepth / 3.0, 0.0, 1.0);
	float amp = (0.06 + wave * 0.95) * mix(0.06, 1.0, shoal);
	float open_sea = clamp(wdepth / 12.0, 0.0, 1.0);
	float near_k = 1.0 - smoothstep(patch_r * 0.55, patch_r * 0.95, distance(w, patch_c));
	vec3 disp;
	vec3 sl;
	float pinch;
	float h = gerstner(w, up, amp, open_sea, steep_k() * shoal, disp, sl, pinch) * near_k;
	vec3 hd = (disp - up * dot(disp, up)) * near_k;
	float rf;
	vec3 g2 = vec3(0.0);
	h += rings(w, g2, rf) * near_k * (1.0 - sim_on * 0.7);
	float bf = 0.0;
	h += blast_waves(w, g2, bf) * near_k;
	h += sim_h(w);
	vec3 tg = vec3(0.0);
	float tf = 0.0;
	float lvl = tsunami(w, sdepth, tg, tf) * smoothstep(-0.4, 0.8, sdepth);
	// the flood: the same water standing higher over the land
	lvl = mix(lvl, max(lvl, fw.x), fw.z);
	h += lvl;
	// the small steep chop as real geometry close to the camera (finer trains only where the
	// triangles are small enough to carry them; their light continues further out)
	float cd = distance(w, CAMERA_POSITION_WORLD);
	float chop_k = (0.75 + wave * 0.6 + chop * 0.5) * mix(0.25, 1.0, shoal) * near_k;
	vec3 cg;
	h += sharp_chop(w, up, chop_k, 4.0 * (0.03 + cd * 0.035), cg) * (1.0 - smoothstep(10.0, 22.0, cd));
	VERTEX = w + hd + up * h;
	wpd = w + hd;
#else
	// far away only the tsunamis lift the sea (you see one coming from far off)
	vec3 tg0 = vec3(0.0);
	float tf0 = 0.0;
	float wd0 = depth_at(w);
	float lvl0 = tsunami(w, wd0, tg0, tf0) * smoothstep(-0.4, 0.8, wd0);
	VERTEX = w + up * mix(lvl0, max(lvl0, fw.x), fw.z);
	wpd = w;
#endif
	NORMAL = up;
}

void fragment() {
	vec3 up = normalize(wp);
	float depth = depth_at(wp);
#ifndef NEAR
	// the fine patch covers the middle
	if (distance(wp, patch_c) < patch_r - 0.4) { discard; }
#endif
	float cam_d = length(VERTEX);
	// the sea ends at the real coast: where the ground is above the water (or a dry hollow that
	// the sea can't reach), there is no sea - waves run up the beach only a little way
	float swash = 0.18 + 0.12 * sin(now * 0.9 + dot(wp, vec3(0.13, 0.11, 0.07)));
	vec4 fw = flood_w(wp);
	if (fw.z < 0.05) {
#ifdef NEAR
		if (depth < -swash && cam_d < 36.0) { discard; }
#endif
		if (depth < -3.5) { discard; }
	}
	// flooded land: the water's depth is the flood's (the ground hides what is below it)
	float sea_depth = depth;
	depth = mix(depth, max(depth, fw.y), fw.z);
	float shoal = clamp(depth / 3.0, 0.0, 1.0);
	float amp = (0.06 + wave * 0.95) * mix(0.06, 1.0, shoal);
	float open_sea = clamp(depth / 12.0, 0.0, 1.0);
	vec3 disp_f;
	vec3 g;
	float pinch;
	float h = gerstner(wp, up, amp, open_sea, steep_k() * shoal, disp_f, g, pinch);
	pinch = max(pinch, 0.04);
	float tsu_foam = 0.0;
	h += tsunami(wp, sea_depth, g, tsu_foam) * smoothstep(-0.4, 0.8, sea_depth);
	// the small steep chop (the same as the geometry close by): its slope lights the facets,
	// its height shades the troughs and lights the thin crests
	float pixc = length(fwidth(wp)) * 0.4;
	vec3 cgr;
	float chop_amp = (0.75 + wave * 0.6 + chop * 0.5) * mix(0.25, 1.0, shoal);
	float chop_h = sharp_chop(wp, up, chop_amp, max(pixc * 6.0, 0.05), cgr);
	g += cgr * 0.5;
	h += chop_h;
	float chop_c = clamp(chop_h / max(0.012 * chop_amp, 0.003), -1.0, 1.0);
	// a fast flood current: white, churned water in streaks
	tsu_foam += fw.z * smoothstep(1.2, 4.5, fw.w) * smoothstep(0.35, 0.75, vnoise(vec2(dot(wp, sim_t1), dot(wp, sim_t2)) * 0.9 + vec2(now * 0.6, 0.0)));
	float rf = 0.0;
	float trail = 0.0;
#ifdef NEAR
	// (the drawn rings are only a light touch now: the simulated water makes the real, uneven
	// rings that run into each other, so splashes don't look like stamped circles)
	vec3 gr = vec3(0.0);
	h += rings(wpd, gr, rf) * (1.0 - sim_on * 0.75);
	float bfoam = 0.0;
	h += blast_waves(wpd, g, bfoam);
	g += gr * (1.0 - sim_on * 0.75);
	rf *= 0.5 + 0.5 * vnoise(vec2(dot(wpd, sim_t1), dot(wpd, sim_t2)) * 3.0);
	// the physical waves: their slope bends the light (the V of the wake shows), steep fronts foam
	float s0 = sim_h(wpd);
	// (central differences exactly one cell wide: the slope of the smoothly read heights is then
	// continuous too - a narrower step shows the cells of the simulation as small squares)
	float sh = sim_size / float(textureSize(sim_tex, 0).x);
	float sx = (sim_h(wpd + sim_t1 * sh) - sim_h(wpd - sim_t1 * sh)) * 0.2 / sh;
	float sz = (sim_h(wpd + sim_t2 * sh) - sim_h(wpd - sim_t2 * sh)) * 0.2 / sh;
	g += (sim_t1 * sx + sim_t2 * sz) / 0.4;
	rf = rf * (1.0 - sim_on * 0.6) + clamp(length(vec2(sx, sz)) * 5.0 - 0.3, 0.0, 0.7);
	rf += clamp(bfoam, 0.0, 1.0);
	h += s0;
	// foam trails: wakes, landings and splashes leave white foam that drifts apart and fades
	trail = sim_foam(wpd);
#endif
	// ---- the small surface: steep, irregular ripples on top of the swell, in three sizes
	// (fine capillary ripples ~13 cm, sharper wavelets ~40 cm, and the distance wavelets below),
	// each moving at its own speed in its own directions; the swell (Gerstner) and the simulated
	// waves above are the medium and large scales. A layer fades out only once it gets smaller
	// than a few pixels on the screen (measured here, per pixel): close by every layer shows,
	// far away nothing shimmers.
	float tk = 1.0 - smoothstep(18.0, 90.0, cam_d);
	vec3 wdir = normalize(wind_dir - up * dot(wind_dir, up));
	vec3 sdir = cross(up, wdir);
	float wind_k = 0.8 + wave * 0.8 + chop * 0.8;
	vec2 nq = vec2(dot(wp, wdir), dot(wp, sdir));
	// the surface is smoother in some patches, rougher in others (wind gusts)
	float gust = 0.5 + 0.5 * sin(nq.x * 0.21 + now * 0.4 + sin(nq.y * 0.17 - now * 0.3) * 2.0);
	// (one pixel's size on the water: fwidth adds the x and y changes of all three axes, about
	// 2.5 times a pixel - scaled back, or every ripple layer faded out 2.5 times too close)
	float pix = length(fwidth(wp)) * 0.4;
	float f_fine = 1.0 - smoothstep(0.003, 0.009, pix);
	float f_small = 1.0 - smoothstep(0.009, 0.028, pix);
	vec3 tiny = vec3(0.0);
	// the facets the LIGHT sees: the same fine ripples, but with their real, steep local angles
	// (each little ripple face tilts 10-30 degrees): the sun and the sky are reflected by many tiny
	// facets around one fixed place instead of as one image that slides with the swell
	vec3 glit = vec3(0.0);
	float rough = 0.0;
	float micro_c = 0.0;        // how much this pixel sits on a ripple crest (-0.3 .. 0.7)
	if (f_fine > 0.01) {
		float e1;
		float c1;
		vec3 fine = steep_ripples(wp, wdir, sdir, 0.06, 2.6, 5, 0.0, e1, c1);
		float kf = f_fine * (0.42 + 0.12 * wind_k + rain * 0.5);
		tiny += fine * kf;
		glit += fine * f_fine * (0.45 + rain * 0.2);
		rough += e1 * kf;
		micro_c += c1 * f_fine;
	}
	if (f_small > 0.01) {
		float e2;
		float c2;
		vec3 small = steep_ripples(wp, wdir, sdir, 0.16, 2.8, 6, 3.7, e2, c2);
		float ks = f_small * (0.48 + 0.16 * wind_k + chop * 0.3);
		tiny += small * ks;
		glit += small * f_small * (0.4 + chop * 0.2);
		rough += e2 * ks * 0.6;
		micro_c += c2 * f_small;
	}
	tiny *= 0.8 + 0.5 * gust;
	// wavelets ALL the way to the horizon: their size grows with the distance - always a few
	// pixels across, so they never flicker - blended smoothly from one size to the next
	float wl_lod = log2(max(cam_d, 5.0) / 5.0);
	float wl_lo = floor(wl_lod);
	float wl_k = wl_lod - wl_lo;
	float wl_lam = 0.22 * exp2(wl_lo);
	// (Dec 18: two sizes, not three - the water was the most expensive thing on the screen)
	vec3 wl = wavelets(wp, wdir, sdir, wl_lam) * (1.0 - wl_k * 0.35)
		+ wavelets(wp, wdir, sdir, wl_lam * 2.0) * wl_k;
	tiny += wl * (0.3 + 0.12 * wind_k) * (0.85 + 0.3 * gust);
	rough = clamp(rough * 0.9 + rain * 0.35 + chop * 0.15, 0.0, 1.0);
	// on a crest (1) or down in a trough (0): the chop and the ripples together
	float crest01 = clamp(0.5 + 0.35 * chop_c + micro_c * 1.6, 0.0, 1.0);
	// rain drops: small expanding rings
	vec2 rc = vec2(wp.x + wp.y * 0.5, wp.z - wp.y * 0.5) * 5.0;
	vec2 cell = floor(rc);
	float phase = fract(now * 1.3 + fract(sin(dot(cell, vec2(12.9, 78.2))) * 437.5));
	float rdist = length(fract(rc) - 0.5);
	// (only some cells get a drop at a time, and each ring sits off-centre in its cell: no grid)
	float rnd = fract(sin(dot(cell, vec2(41.3, 17.9))) * 9137.1);
	vec2 rcen = vec2(0.3) + 0.4 * vec2(rnd, fract(rnd * 7.13));
	rdist = length(fract(rc) - rcen);
	float drop = rain * step(1.0 - clamp(rain * 0.45, 0.0, 0.45), rnd) * (1.0 - smoothstep(0.0, 0.05, abs(rdist - phase * 0.3))) * (1.0 - phase) * tk;
	// the Gerstner normal: tilted by the slope, steeper where the crests are pinched
	vec3 slope = g - up * dot(g, up);
	// (the swell only partly tilts the normal: big slopes made the whole reflection - and the
	// sun in it - sway over large areas; the fine ripples give the small, fixed-place wobble)
	vec3 n = normalize(up * pinch - slope * 0.5 + tiny + vec3(drop * 0.4, 0.0, drop * 0.4));
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	NORMAL = nv;
	// the normal for reflections and highlights: steep fine facets, the swell only a little (its
	// big slopes moved the whole sun reflection around)
	vec3 nr_w = normalize(up * pinch - slope * 0.1 + glit * 0.12 + wl * 0.04 + vec3(drop * 0.4, 0.0, drop * 0.4));
	vec3 nr = normalize((VIEW_MATRIX * vec4(nr_w, 0.0)).xyz);
	// where the ripples are too small to draw (far away), their facets still scatter the light:
	// the highlight gets as wide as their angles would make it (a calm, wide sparkle road there
	// instead of a sharp sun image that jumps around)
	float lost = (1.0 - f_fine) * 0.003 + (1.0 - f_small) * 0.004 + 0.0007 + rough * 0.002;
	// colour by depth: clear turquoise in the shallows, deep blue in the deep
	// (the turquoise reaches out a long way before the water turns full blue)
	float dk = 1.0 - exp(-max(depth, 0.0) * 0.12);
	// ONE colour everywhere: the turquoise of the planet's water. (It used to change with the
	// depth and the distance, and the depth maps made bands / strips of different colour.)
	// clear turquoise over the sand of the shallows, dark navy where it is deep (the turquoise
	// only close by, where the depth is known exactly - far away the coarse depth map made bands)
	float shallow_k = exp(-max(depth, 0.0) * 0.45) * (1.0 - smoothstep(40.0, 60.0, cam_d));
	vec3 water = mix(deep.rgb, shallow.rgb, shallow_k);
	dk *= 0.0;
	// the thin tops of the waves let light through: they glow turquoise
	float crest_h = clamp(h / max(amp * 1.2, 0.05), -1.0, 1.0);
	water = mix(water, shallow.rgb, clamp(crest_h * 0.3, 0.0, 0.22));
	// a little darker in the troughs
	water *= 1.0 - clamp(-crest_h, 0.0, 1.0) * 0.04;
	// the chop: its troughs clearly darker, its thin crests lighter and see-through turquoise
	// (this is what makes small peaks read as peaks, not as lines on a flat sheet)
	water *= 1.0 - clamp(-chop_c, 0.0, 1.0) * 0.06;
	water = mix(water, shallow.rgb, clamp(chop_c, 0.0, 1.0) * 0.05);
	// the small ripples too: dark little troughs, light little crests
	water *= 0.99 + 0.02 * crest01;
	// relief: ripple faces turned to the sun lighter, faces turned away darker
	vec3 sun_t = normalize(sun_dir - up * dot(sun_dir, up) + up * 0.0001);
	float relief = dot(glit + tiny, sun_t);
	water *= 1.0 + clamp(relief, -0.7, 0.7) * 0.04;
	// ---- foam
	// (beach foam and breaking waves only near you, where the depth is known exactly - far
	// away the coarse depth map drew stripes of foam)
	float near_depth_k = 1.0 - smoothstep(30.0, 45.0, cam_d);
	float shore_lace = vnoise(wp.xz * 3.1 + now * 0.25) * 0.6 + vnoise(wp.xz * 9.0 - now * 0.4) * 0.4;
	float shore = (1.0 - smoothstep(0.01, 0.07, depth)) * near_depth_k * smoothstep(0.42, 0.62, shore_lace) * 0.8;
	float breaker = smoothstep(0.75, 1.0, sin(depth * 3.2 + now * 1.7 + sin(wp.x * 0.3 + wp.z * 0.2) * 1.5)) * (1.0 - smoothstep(0.3, 2.2, depth)) * step(0.0, depth) * near_depth_k;
	// (soft grain: a hash of 11 cm cells drew the whitecaps as a pattern of little squares)
	float grain = vnoise(vec2(dot(wp, wdir), dot(wp, sdir)) * 6.0 + vec2(now * 0.3, 0.0));
	// whitecaps: where the Gerstner crests are pinched the water breaks; the wind tears the foam
	// into streaks (more in a storm)
	vec2 sq = vec2(dot(wp, wdir) * 0.6, dot(wp, sdir) * 2.2);
	float streak = 0.5 + 0.5 * sin(sq.x * 1.7 + sin(sq.y * 0.9) * 2.0 + now * 0.5) * sin(sq.y * 1.3 + now * 0.3);
	float crest = smoothstep(0.42, 0.08, pinch) * clamp(wave * 1.6 + chop * 1.2 - 0.05, 0.0, 1.0);
	float caps = crest * (0.35 + 0.65 * streak) * (0.55 + 0.45 * grain) * tk_foam(cam_d);
	// the foam trails are lacy at their thin edges and solid white where they are thick
	vec2 fq = vec2(dot(wpd, wdir), dot(wpd, sdir));
	float lace = vnoise(fq * 2.6 + vec2(now * 0.05, 0.0)) * 0.6 + vnoise(fq * 7.5 - vec2(0.0, now * 0.08)) * 0.4;
	// solid white foam with a crisp ragged edge (like the white wake behind a jet ski)
	float trail_w = smoothstep(0.26, 0.31, trail * (0.7 + 0.6 * lace));
	float foam = shore * (0.55 + 0.45 * grain) + breaker * (0.4 + 0.5 * grain) + rf * 0.8 + tsu_foam * (0.6 + 0.4 * grain)
		+ drop * 0.5 + caps + trail_w * 0.7;
	foam = clamp(foam, 0.0, 1.0);
	// light under the foam: bubbly turquoise water just around it
	water = mix(water, shallow.rgb, clamp(trail * 1.2, 0.0, 0.2) * (1.0 - foam));
	water = mix(water, vec3(0.86, 0.88, 0.88), foam);
	// ---- reflections
	vec3 rv = reflect(-VIEW, nr);
	vec3 up_v = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	// (the sky changes all the way from the horizon to the zenith, so every tilt of a ripple
	// facet mirrors a slightly different sky - that is what shows the ripples when you look
	// down on the water; a sky that is one colour above 30 degrees made them invisible)
	float r_el = dot(rv, up_v);
	vec3 refl = mix(horizon_col.rgb, sky_col.rgb, smoothstep(-0.05, 0.75, r_el)) * mix(1.0, 0.78, smoothstep(0.55, 1.0, r_el));
	// the reflected sky has clouds in it: the ripples bend them into broken, moving shapes (a
	// smooth sky gradient showed no distortion at all, so the sea looked like a mirror)
	vec3 rw = (INV_VIEW_MATRIX * vec4(rv, 0.0)).xyz;
	float rup = dot(rw, up);
	vec2 cq = vec2(dot(rw, wdir), dot(rw, sdir)) / max(rup + 0.15, 0.08);
	float cl = vnoise(cq * 1.6 + vec2(now * 0.02, 0.0)) * 0.65 + vnoise(cq * 4.1 - vec2(0.0, now * 0.03)) * 0.35;
	cl = smoothstep(0.45, 0.8, cl) * (1.0 - rain * 0.5) * smoothstep(-0.05, 0.25, rup);
	refl = mix(refl, mix(horizon_col.rgb, vec3(1.0), 0.6), cl * 0.3);
	// Schlick fresnel: the sky shows at grazing angles, you look into the water from above
	float fr = 0.03 + 0.97 * pow(1.0 - clamp(dot(normalize((VIEW_MATRIX * vec4(normalize(up * pinch - slope * 0.1), 0.0)).xyz), VIEW), 0.0, 1.0), 5.0);
	vec3 sv = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	// the sun glitters on the small ripples (see glitter_cells): sparkles around the one place
	// where the calm sea mirrors the sun. The swell tilts that place only a little, so the sparkle
	// field stays put; its size comes from the ripples' tilt (a few degrees - more in wind and rain).
	vec3 n0 = normalize(up * pinch - slope * 0.1 + wl * 0.06);
	vec3 Vw = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 Lw = normalize(sun_dir);
	float g_sig = 0.014 + 0.006 * wind_k + rain * 0.015 + chop * 0.008;
	// (each sparkle a few pixels across at every distance: the cell size follows the pixel size,
	// blended between two sizes so nothing pops)
	float g_lod = log2(max(pix * 4.0, 0.035) / 0.035);
	float g_lo = floor(g_lod);
	float g_k = g_lod - g_lo;
	float g_cs = 0.035 * exp2(g_lo);
	float glint = glitter_cells(nq, g_cs, n0, wdir, sdir, Vw, Lw, g_sig, 0.03) * (1.0 - g_k)
		+ glitter_cells(nq + vec2(17.3, 5.1), g_cs * 2.0, n0, wdir, sdir, Vw, Lw, g_sig, 0.03) * g_k;
	glint = min(glint * 0.55, 0.42);
	// a faint sheen over the sparkle field, so it reads as one calm patch of light (kept well
	// under the bloom threshold: no big glowing disc)
	float d0 = dot(reflect(-Vw, n0), Lw);
	glint += 0.07 * exp(-(1.0 - d0) / (4.0 * g_sig * g_sig));
	// looking towards the sun through a wave: light shines through its top (turquoise glow)
	float back = pow(clamp(dot(-VIEW, sv), 0.0, 1.0), 4.0) * clamp(crest_h + 0.2, 0.0, 1.0);
	vec3 sss = shallow.rgb * back * 0.25 * (1.0 - foam);
	// from far away (and from high up) the sea is one even colour: blue or grey by planet
	// (no change of colour with distance any more)
	// the final colour: the bright water, the sky mirrored at grazing angles (a little lighter
	// than the sky itself), light through the wave tops and the sun's glitter; darker at night
	vec3 col = water * mix(0.22, 1.0, day);
	// the waves are lit by the sun: faces turned to the sun lighter, faces turned away darker
	// (this gives the water its moving texture)
	float lit = dot(normalize(up * pinch - slope * 0.5), normalize(sun_dir));
	// (strong contrast: every little wavelet shows as a lighter and a darker face)
	col *= mix(0.9, 1.06, clamp(lit * 0.5 + 0.5, 0.0, 1.0)) * (1.0 - foam) + foam;
	// (only a light touch of sky: at a flat angle the mirrored sky used to cover the whole sea
	// further away, so the turquoise was only seen in a strip close by)
	// the sky is mirrored by the crests and the faces turned up towards it; the troughs between
	// them see the next ripple (water), not the sky - so the reflection breaks into countless
	// small, moving pieces instead of a smooth band
	col = mix(col, mix(refl, water, 0.12) * mix(0.15, 1.0, day), min(fr, 0.8) * (1.0 - foam));
	// (the scene's haze washed the sea out to a pale grey-blue a short way off: the water has its
	// own, much lighter haze, only towards the horizon)
	// (no haze: the water keeps its colour all the way to the horizon)
	col += sss * day + vec3(1.0, 0.97, 0.9) * glint * day * (1.0 - foam);
#ifndef UNDER
	// seen from above: coloured water, a little see-through - the sand, rocks and plants of
	// the shallows (and the ground under a flood) show through faintly; deeper water, a flat
	// view angle (the sky's reflection) and foam are less see-through
	// (above or below is decided by where the camera is, not by which side of the triangles
	// faces it - the triangles' winding must not decide what you see)
	bool above = dot(CAMERA_POSITION_WORLD - (wpd + up * h), up) > 0.0;
	// (no cut-off by the depth map: land above the water simply covers it)
	if (!above) { discard; }
	ALBEDO = col;
	float graze = 1.0 - clamp(dot(nv, VIEW), 0.0, 1.0);
	ALPHA = clamp(mix(0.25, 0.95, smoothstep(0.1, 4.0, depth)) + graze * graze * 0.45 + foam * 0.7, 0.0, 1.0);
#else
	// second pass: only the surface seen from below
	bool above_u = dot(CAMERA_POSITION_WORLD - (wpd + up * h), up) > 0.0;
	if (above_u) { discard; }
	{
		// seen from under the water: a bright rippling window straight up, darker at an angle
		vec3 nb = -nv;
		float straight = clamp(dot(nb, VIEW), 0.0, 1.0);
		float window = smoothstep(0.55, 0.85, straight);
		float caust = 0.5 + 0.5 * sin(wp.x * 2.3 + now * 1.6 + sin(wp.z * 1.7 + now)) * sin(wp.z * 2.1 - now * 1.3);
		vec3 under = mix(deep.rgb * 0.35, mix(shallow.rgb, sky_col.rgb, 0.5) * (0.6 + 0.4 * caust), window);
		NORMAL = nb;
		ALBEDO = under * (0.15 + 0.85 * day) * (0.5 + window) + vec3(1.0) * (rf + trail_w) * 0.3;
		// seen from below: partly see-through (you can make out the sky and the capsule above)
		ALPHA = 0.6;
	}
#endif
}
"""
