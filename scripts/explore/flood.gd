class_name FloodSim
extends Node3D
## Water on the land: a flood simulation on a grid of N x N cells (CELL m each) lying on the
## ground around the player. Every cell knows the real height of the ground (the terrain with
## its craters) and how much water stands on it. Water flows between neighbouring cells along
## the slope of the water SURFACE (a "virtual pipe" shallow-water model): it runs downhill,
## fills hollows first, climbs a beach only as far as its momentum carries it, goes around
## high ground and drains back into the sea.
## The sea cells are held at the sea level of the moment (calm sea + a passing tsunami + storm
## surge): when a tsunami arrives the sea rises there and pours onto the land; when it has
## gone, the land drains back into the sea. Anywhere else the amount of water only changes by
## slow soaking into the ground - water never appears out of nowhere.
## Not drawn by itself: the water surface goes into a float texture (shader globals sw_flood*)
## and the SEA draws it (WaterSurface: where the land is flooded the same sea stands higher,
## with its waves, colour and foam); the real terrain hides everything below the ground, so the
## waterline is exactly where the water meets the ground. The same texture bends the plants in
## the current and darkens wet ground;
## depth_at() / flow_at() tell the explorer, the animals and the capsule.
## The grid only works while there is water on the land or a tsunami is coming; otherwise it
## sleeps (costs nothing).
## (Dec 23) Each step runs as a task on another processor core (it took 6-8 ms of every frame
## while a tsunami was on the land). While a task runs it owns w, qx, qy, kk, damp, out and _ext;
## everybody else reads the last finished step (pw, pqx, pqy). b and sea only change between steps.

const N := 64                    # (256 m square: a whole low island fits in it)
const CELL := 4.0
const SIZE := N * CELL
const G := 9.8
const BUDGET_US := 2600         # for reading the ground of a new grid position
const BAKE_CALM_US := 900       # moving the grid along while all is calm
const STEP_PAUSE := 0.045        # a step at most every 45 ms (the shaders blend from one to the next)
const MAX_DT := 0.3
const SOAK := 0.008             # m/s of standing water soaking into the ground (puddles left behind go in ~1-2 min)
const DRY_TIME := 60.0          # wet ground dries in about a minute after the water has gone
const CALM_LEVEL := 0.25        # the wave has passed when the sea at the coast is lower than this
const DRAIN_TAU := 16.0         # after the wave the water left on the land halves every ~11 s ...
const DRAIN_END := 75.0         # ... and is completely gone this many seconds after the wave
var calm_t := 0.0               # real seconds since the wave has passed (0 = water still coming)
var sea_high := 0.0             # highest sea (above the calm level) in the grid, last step
var _sh := 0.0
var _last_step_ms := 0
var step_real := 0.0            # real seconds the last step stands for

var world: SphereWorld
var centre := Vector3.ZERO      # middle of the grid (on the planet radius)
var t1 := Vector3.RIGHT
var t2 := Vector3.FORWARD
var b := PackedFloat32Array()   # ground height of every cell (above the planet radius)
var w := PackedFloat32Array()   # water standing on it (m)
var qx := PackedFloat32Array()  # flow through the face to the next cell along t1 (m^2/s)
var qy := PackedFloat32Array()  # ... along t2
var kk := PackedFloat32Array()  # outflow limiter of each cell (never more water out than it has)
var sea := PackedByteArray()    # 1 = open sea cell
var damp := PackedFloat32Array()  # wet ground after the water has gone (1 .. 0)
var out := PackedFloat32Array() # texture data: RGBA float per cell
var pw := PackedFloat32Array()   # the last finished step, for depth_at / flow_at
var pqx := PackedFloat32Array()
var pqy := PackedFloat32Array()
var _task := -1                  # the step running on another core (-1: none)
var _bytes := PackedByteArray()
var _tsu: Array = []             # the tsunamis when the step began
var _wr := 0.0
var _digs: Array = []            # craters waiting for the step to end: [place, reach]
var img: Image
var tex: ImageTexture
var tex_prev: ImageTexture        # the step before: the shaders blend from it to tex over a step
var _blend_t := 0.0
var _blend_len := 0.1
var _prev_centre := Vector3.ZERO
var mesh_mi: MeshInstance3D
var mat: ShaderMaterial

# baking the ground of a new grid position (spread over frames)
var bake_i := -1
var nb := PackedFloat32Array()
var nsea := PackedByteArray()
var n_centre := Vector3.ZERO
var n_t1 := Vector3.RIGHT
var n_t2 := Vector3.FORWARD
var ready_k := false

var dt := 0.1
var since := 0.0
var land_water := 0.0           # water on the land (m^3)
var max_depth := 0.0
var _lw := 0.0                  # (summed up during the step, then published)
var _md := 0.0
var damp_left := false
var active := false
var steps := 0
var surge := 0.0                # storm surge (m)


func setup(w0: SphereWorld) -> void:
	world = w0
	name = "Flood"
	var nn := N * N
	b.resize(nn)
	w.resize(nn)
	qx.resize(nn)
	qy.resize(nn)
	kk.resize(nn)
	damp.resize(nn)
	sea.resize(nn)
	out.resize(nn * 4)
	pw = w.duplicate()             # (a copy: packed arrays are shared, not copied, by "=")
	pqx = qx.duplicate()
	pqy = qy.duplicate()
	img = Image.create(N, N, false, Image.FORMAT_RGBAF)
	img.fill(Color(0, -2.0, 0, 0))
	tex = ImageTexture.create_from_image(img)
	tex_prev = ImageTexture.create_from_image(img)
	_build_mesh()
	ExploreShaders.set_flood(tex, Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD, SIZE, 0.0, world.radius)


func _build_mesh() -> void:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in N:
		for i in N:
			verts.append(Vector3.ZERO)
			uvs.append(Vector2(i, j))
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			idx.append_array(PackedInt32Array([a, a + 1, a + N, a + 1, a + N + 1, a + N]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mat = ShaderMaterial.new()
	mat.shader = ShaderStore.of(FLOOD_SHADER)
	var look := world.water_look()
	mat.set_shader_parameter("sea_col", look[0])
	mat.set_shader_parameter("deep_col", look[1])
	mat.set_shader_parameter("sky_col", world.biome["sky_top"])
	mat.set_shader_parameter("planet_r", world.radius)
	mat.set_shader_parameter("cell", CELL)
	mat.set_shader_parameter("n", float(N))
	mat.set_shader_parameter("flood", tex)
	mesh_mi = MeshInstance3D.new()
	mesh_mi.mesh = m
	mesh_mi.material_override = mat
	mesh_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_mi.custom_aabb = AABB(-Vector3.ONE * world.radius * 2.0, Vector3.ONE * world.radius * 4.0)
	mesh_mi.visible = false
	add_child(mesh_mi)


# ================================================================== queries
## Fractional cell coordinates of p (cell (i, j) has its centre at (i, j))
func _cell_f(p: Vector3) -> Vector2:
	var q := p.normalized() * world.radius - centre
	return Vector2(q.dot(t1), q.dot(t2)) / CELL + Vector2(N, N) * 0.5 - Vector2(0.5, 0.5)


## Depth of flood water standing on the land at p (0 = none; the open sea is not counted)
func depth_at(p: Vector3) -> float:
	if not ready_k or land_water <= 0.0:
		return 0.0
	var f := _cell_f(p)
	if f.x < 0.0 or f.y < 0.0 or f.x > N - 1.001 or f.y > N - 1.001:
		return 0.0
	var i := int(f.x)
	var j := int(f.y)
	var fu := f.x - i
	var fv := f.y - j
	var a := j * N + i
	var d00 := 0.0 if sea[a] == 1 else pw[a]
	var d10 := 0.0 if sea[a + 1] == 1 else pw[a + 1]
	var d01 := 0.0 if sea[a + N] == 1 else pw[a + N]
	var d11 := 0.0 if sea[a + N + 1] == 1 else pw[a + N + 1]
	var dep := lerpf(lerpf(d00, d10, fu), lerpf(d01, d11, fu), fv)
	# (the ground under p may be higher or lower than the cell's average)
	var surf := lerpf(lerpf(b[a] + pw[a], b[a + 1] + pw[a + 1], fu), lerpf(b[a + N] + pw[a + N], b[a + N + 1] + pw[a + N + 1], fu), fv)
	if dep <= 0.003:
		return 0.0
	return maxf(0.0, minf(surf - world.terrain.height(p.normalized()), dep * 1.6))


## Speed and direction of the flood water at p (m/s, along the ground)
func flow_at(p: Vector3) -> Vector3:
	if not ready_k or land_water <= 0.0:
		return Vector3.ZERO
	var f := _cell_f(p)
	var i := clampi(int(roundf(f.x)), 1, N - 2)
	var j := clampi(int(roundf(f.y)), 1, N - 2)
	if f.x < 0.0 or f.y < 0.0 or f.x > N - 1 or f.y > N - 1:
		return Vector3.ZERO
	var a := j * N + i
	if pw[a] < 0.02:
		return Vector3.ZERO
	var u := 0.5 * (pqx[a - 1] + pqx[a]) / maxf(pw[a], 0.08)
	var v := 0.5 * (pqy[a - N] + pqy[a]) / maxf(pw[a], 0.08)
	var vec := t1 * clampf(u, -9.0, 9.0) + t2 * clampf(v, -9.0, 9.0)
	var up := p.normalized()
	return vec - up * vec.dot(up)


## Is something going on (water on the land, a tsunami coming)?
func busy() -> bool:
	return active


# ================================================================== the grid follows the player
func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("flood", _pt)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _update_frame(delta: float) -> void:
	if world == null or world.water == null:
		return
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_publish()
	if _task < 0 and not _digs.is_empty():
		for dg: Array in _digs:
			_dig(dg[0], dg[1])
		_digs.clear()
	var view := world.player_pos()
	if view.length() < 1.0:
		return
	var vp := view.normalized() * world.radius
	since += delta
	_blend_t += delta
	ExploreShaders.set_flood_blend(clampf(_blend_t / _blend_len, 0.0, 1.0))
	# a tsunami on its way here, or a storm surge
	# (no storm surge: it kept the low beaches under water for as long as a storm lasted)
	surge = 0.0
	var coming := world.water.tsunami_near(vp, SIZE * 0.5 + 140.0)
	# after the wave: the sea at the coast is back down -> the land drains, on the clock
	# (in real seconds, so it is gone in time even when the grid runs behind on a slow frame)
	if sea_high > CALM_LEVEL or (coming and land_water <= 0.02):
		calm_t = 0.0
	elif land_water > 0.02 or damp_left:
		calm_t += delta
	active = coming or land_water > 0.02 or surge > 0.0
	# a new place for the grid: first time, or the player went far (only moved when it is calm,
	# or when the player has really left - the water then moves with it, cell by cell)
	if bake_i < 0:
		var far := centre == Vector3.ZERO or vp.distance_to(centre) > SIZE * (0.42 if active else 0.22)
		if far:
			_start_bake(vp)
	if bake_i >= 0:
		_bake(Time.get_ticks_usec())
		return
	if not ready_k:
		return
	if not active and not damp_left:
		if mesh_mi.visible:
			mesh_mi.visible = false
			ExploreShaders.set_flood(tex, centre, t1, t2, SIZE, 0.0, world.radius)
		return
	if mesh_mi.visible:
		var dark := float(world.weather.dark) if world.weather else 0.0
		mat.set_shader_parameter("light", clampf(world.daylight, 0.07, 1.0) * (1.0 - dark * 0.55))
	if _task < 0 and since >= STEP_PAUSE:
		_begin_step()
		_task = WorkerThreadPool.add_task(_step, false, "flood step")


func _start_bake(vp: Vector3) -> void:
	var u := vp.normalized()
	var bs := SphereTerrain.surface_basis(u, 0.0)
	n_centre = u * world.radius
	n_t1 = bs.x
	n_t2 = bs.z
	nb.resize(N * N)
	nsea.resize(N * N)
	bake_i = 0


func _cell_dir(c: Vector3, a1: Vector3, a2: Vector3, i: int, j: int) -> Vector3:
	return (c + a1 * ((i + 0.5) * CELL - SIZE * 0.5) + a2 * ((j + 0.5) * CELL - SIZE * 0.5)).normalized()


func _bake(t0: int) -> void:
	# (a small slice per frame: the grid follows you in the background - it cost 2.6 ms in every
	# frame while flying; a tsunami on the way still gets the bigger budget)
	var budget := BUDGET_US if active else BAKE_CALM_US
	while bake_i < N * N and Time.get_ticks_usec() - t0 < budget:
		var i := bake_i % N
		var j := bake_i / N
		var d := _cell_dir(n_centre, n_t1, n_t2, i, j)
		var h := world.terrain.height(d)
		nb[bake_i] = h
		nsea[bake_i] = 1 if world.terrain.is_sea(d, h) else 0
		bake_i += 1
	if bake_i < N * N or _task >= 0:
		return
	# the water already on the land moves over to the new grid (nearest cell)
	var nw := PackedFloat32Array()
	var nd := PackedFloat32Array()
	nw.resize(N * N)
	nd.resize(N * N)
	# (only when there is water or wet ground to carry over: otherwise this loop made a stutter
	# every time the grid moved while flying)
	if ready_k and (land_water > 0.0 or damp_left):
		for k in N * N:
			var dk := _cell_dir(n_centre, n_t1, n_t2, k % N, k / N)
			var f := _cell_f(dk)
			var oi := int(roundf(f.x))
			var oj := int(roundf(f.y))
			if oi >= 0 and oj >= 0 and oi < N and oj < N:
				var o := oj * N + oi
				if nsea[k] == 0 and sea[o] == 0:
					nw[k] = maxf(0.0, w[o] + b[o] - nb[k]) if w[o] > 0.0 else 0.0
				nd[k] = damp[o]
	centre = n_centre
	t1 = n_t1
	t2 = n_t2
	b = nb.duplicate()
	sea = nsea.duplicate()
	w = nw
	damp = nd
	qx.fill(0.0)
	qy.fill(0.0)
	kk.fill(1.0)
	for k in N * N:
		if sea[k] == 1:
			w[k] = maxf(0.0, world.water_level - b[k])
	bake_i = -1
	ready_k = true
	pw = w.duplicate()             # (a copy: packed arrays are shared, not copied, by "=")
	pqx = qx.duplicate()
	pqy = qy.duplicate()
	mat.set_shader_parameter("c", centre)
	mat.set_shader_parameter("t1", t1)
	mat.set_shader_parameter("t2", t2)


## Re-reads the ground of the cells around a new crater (craters change the ground)
func ground_changed(p: Vector3, reach: float) -> void:
	if _task >= 0:
		_digs.append([p, reach])
	else:
		_dig(p, reach)


func _dig(p: Vector3, reach: float) -> void:
	if not ready_k:
		return
	var f := _cell_f(p)
	var rc := int(ceil(reach / CELL)) + 1
	for j in range(maxi(0, int(f.y) - rc), mini(N, int(f.y) + rc + 1)):
		for i in range(maxi(0, int(f.x) - rc), mini(N, int(f.x) + rc + 1)):
			var k := j * N + i
			var d := _cell_dir(centre, t1, t2, i, j)
			var h := world.terrain.height(d)
			# (keeps the water surface where it was: a crater under water just gets deeper)
			if sea[k] == 0 and w[k] > 0.0:
				w[k] = maxf(0.0, w[k] + b[k] - h)
			b[k] = h
			sea[k] = 1 if world.terrain.is_sea(d, h) else 0


# ================================================================== one step of the water
## What the step needs from the game, noted down before it starts on its own core
func _begin_step() -> void:
	# (a slow frame rate: the water catches up with bigger steps, as big as stays stable - a wave
	# crosses at most half a cell per step - and keeps the rest of the time for the next steps,
	# up to 2 s behind)
	var c := sqrt(G * maxf(max_depth, 0.5))
	dt = clampf(minf(since, minf(MAX_DT, 0.5 * CELL / c)), 0.02, MAX_DT)
	since = minf(since - dt, 2.0) if since > dt else 0.0
	var now_ms := Time.get_ticks_msec()
	step_real = clampf((now_ms - _last_step_ms) / 1000.0, 0.0, 2.0) if _last_step_ms > 0 else dt
	_last_step_ms = now_ms
	_calm = calm_t
	_tsu = world.water.tsunami_state()
	_wr = world.water_radius()
	_level = world.water_level
var _calm := 0.0
var _level := 0.0
var _damp_left := false


## One whole step (runs on another core: nothing here may touch the scene)
func _step() -> void:
	_sh = 0.0
	_lw = 0.0
	_md = 0.0
	_damp_left = false
	for j in N:
		_flux_row(j)
	for j in N:
		_limit_row(j)
	for j in N:
		_scale_row(j)
	for j in N:
		_water_row(j)
	for j in N:
		_ext_row(j)
	for j in N:
		_out_row(j)
	_bytes = out.to_byte_array()


## The finished step becomes what the game sees
func _publish() -> void:
	land_water = _lw
	max_depth = _md
	sea_high = _sh
	damp_left = _damp_left
	pw = w.duplicate()             # (a copy: packed arrays are shared, not copied, by "=")
	pqx = qx.duplicate()
	pqy = qy.duplicate()
	# (Dec 16) the last step becomes "prev" and the shaders blend over to the new one
	# during the next step: the water moves on continuously, not in jumps. When the grid
	# has moved, both are the new step.
	var moved := centre != _prev_centre
	_prev_centre = centre
	if not moved:
		tex_prev.update(img)
	img.set_data(N, N, false, Image.FORMAT_RGBAF, _bytes)
	tex.update(img)
	if moved:
		tex_prev.update(img)
	var show := land_water > 0.02 or damp_left
	mesh_mi.visible = false     # (the sea itself draws the flood: WaterSurface flood_w)
	ExploreShaders.set_flood(tex, centre, t1, t2, SIZE, 1.0 if show else 0.0, world.radius, tex_prev)
	_blend_len = clampf(lerpf(_blend_len, maxf(step_real, 0.016), 0.5), 0.016, 0.6)
	_blend_t = 0.0
	steps += 1


## Flow through the faces of row j: driven by the difference of the water SURFACES, only as
## deep as the water above the higher of the two grounds (a ridge stops it), slowed by friction
## (shallow sheets of water much more than deep water)
func _flux_row(j: int) -> void:
	for i in N:
		var a := j * N + i
		var ea := b[a] + w[a]
		if i < N - 1:
			qx[a] = _face(qx[a], ea, b[a], b[a + 1] + w[a + 1], b[a + 1])
		if j < N - 1:
			qy[a] = _face(qy[a], ea, b[a], b[a + N] + w[a + N], b[a + N])


func _face(q: float, ea: float, ba: float, ec: float, bc: float) -> float:
	var hf := maxf(ea, ec) - maxf(ba, bc)
	if hf <= 0.002:
		return 0.0
	q = q * exp(-dt * (0.12 + 0.35 / (hf + 0.15))) + dt * G * hf * (ea - ec) / CELL
	var cap := hf * sqrt(G * hf) * 1.2
	return clampf(q, -cap, cap)


## Never more water out of a cell than it holds (the sea is endless)
func _limit_row(j: int) -> void:
	for i in N:
		var a := j * N + i
		if sea[a] == 1:
			kk[a] = 1.0
			continue
		var outq := 0.0
		if i < N - 1:
			outq += maxf(qx[a], 0.0)
		if i > 0:
			outq += maxf(-qx[a - 1], 0.0)
		if j < N - 1:
			outq += maxf(qy[a], 0.0)
		if j > 0:
			outq += maxf(-qy[a - N], 0.0)
		var vol_out := outq * dt * CELL
		var have := w[a] * CELL * CELL
		kk[a] = 1.0 if vol_out <= have else (have / vol_out if vol_out > 0.0 else 1.0)


func _scale_row(j: int) -> void:
	for i in N:
		var a := j * N + i
		if i < N - 1:
			var q := qx[a]
			qx[a] = q * (kk[a] if q > 0.0 else kk[a + 1])
		if j < N - 1:
			var q2 := qy[a]
			qy[a] = q2 * (kk[a] if q2 > 0.0 else kk[a + N])


## The water of row j after this step; sea cells follow the sea level (with the tsunami)
func _water_row(j: int) -> void:
	var tsu := not _tsu.is_empty()
	for i in N:
		var a := j * N + i
		if sea[a] == 1:
			var s := _level + surge
			if tsu:
				s += WaterSurface.tsunami_height_in(_tsu, _cell_dir(centre, t1, t2, i, j), _wr, _level - b[a])
			w[a] = maxf(0.0, s - b[a])
			_sh = maxf(_sh, s - _level)
			continue
		var net := 0.0
		if i > 0:
			net += qx[a - 1]
		if i < N - 1:
			net -= qx[a]
		if j > 0:
			net += qy[a - N]
		if j < N - 1:
			net -= qy[a]
		var nw := maxf(0.0, w[a] + dt * net / CELL)
		if nw > 0.0:
			nw = maxf(0.0, nw - dt * SOAK)
			if _calm > 0.0:
				# the wave has passed: what has not run back into the sea soaks away quickly
				# (counted in real time), and after DRAIN_END s nothing is left at all
				nw = 0.0 if _calm > DRAIN_END else maxf(0.0, nw * exp(-step_real / DRAIN_TAU) - step_real * 0.004)
		w[a] = nw
		if nw > 0.01:
			damp[a] = 1.0
		elif damp[a] > 0.0:
			damp[a] = maxf(0.0, damp[a] - maxf(dt, step_real) / DRY_TIME)
		if damp[a] > 0.0:
			_damp_left = true
		_lw += nw * CELL * CELL
		_md = maxf(_md, nw)


## The picture: R surface height, G depth (or, on dry ground: -damp, -2 - damp where nothing is
## drawn), B A flow along t1 / t2.
## The water surface carries on flat for two cells into the dry ground (the terrain hides it, so
## the waterline is exactly on the ground): the first dry cell is drawn, the second only where
## the triangles lean towards the first - further out the surface is not drawn at all.
var _ext := PackedFloat32Array()


func _ext_row(j: int) -> void:
	if _ext.size() != N * N:
		_ext.resize(N * N)
	for i in N:
		var a := j * N + i
		var e := -INF
		if sea[a] == 0 and w[a] <= 0.004:
			for nb2: int in [a - 1, a + 1, a - N, a + N]:
				if nb2 < 0 or nb2 >= N * N or (nb2 == a - 1 and i == 0) or (nb2 == a + 1 and i == N - 1):
					continue
				if sea[nb2] == 0 and w[nb2] > 0.004:
					e = maxf(e, b[nb2] + w[nb2])
		_ext[a] = e


func _out_row(j: int) -> void:
	for i in N:
		var a := j * N + i
		var o := a * 4
		if sea[a] == 1:
			# open sea: its level (with the storm surge and the tsunami) - the sea drawing follows it
			out[o] = b[a] + w[a]
			out[o + 1] = w[a]
			out[o + 2] = 0.0
			out[o + 3] = 0.0
			continue
		var wet := sea[a] == 0 and w[a] > 0.004
		if wet:
			out[o] = b[a] + w[a]
			out[o + 1] = w[a]
			var wd := maxf(w[a], 0.08)
			out[o + 2] = clampf(0.5 * ((qx[a - 1] if i > 0 else 0.0) + qx[a]) / wd, -9.0, 9.0)
			out[o + 3] = clampf(0.5 * ((qy[a - N] if j > 0 else 0.0) + qy[a]) / wd, -9.0, 9.0)
			continue
		var e := _ext[a]
		if e > -INF and sea[a] == 0:
			# rising ground (a bank): the flat surface runs on into it and the ground hides the
			# rest. Lower ground the water has not reached yet (the front of a flood): the edge
			# slopes down to the ground there instead of hanging in the air as a flat sheet
			out[o] = minf(e, b[a] - 0.05)
			out[o + 1] = -damp[a] * 0.9
		else:
			# second ring (all 8 neighbours, so no triangle of a drawn cell reaches further out):
			# not drawn itself, and never above its own ground; everything else lies hidden
			var e2 := -INF
			for dj in [-1, 0, 1]:
				for di in [-1, 0, 1]:
					var ii: int = i + di
					var jj: int = j + dj
					if ii < 0 or jj < 0 or ii >= N or jj >= N or (di == 0 and dj == 0):
						continue
					if _ext[jj * N + ii] > -INF:
						e2 = maxf(e2, _ext[jj * N + ii])
			out[o] = minf(e2, b[a] - 0.05) if e2 > -INF and sea[a] == 0 else minf(b[a], _level) - 3.0
			out[o + 1] = -2.0 - damp[a]
		out[o + 2] = 0.0
		out[o + 3] = 0.0


const FLOOD_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, unshaded, fog_disabled;
uniform sampler2D flood : filter_nearest, repeat_disable;
uniform vec3 c = vec3(0.0);
uniform vec3 t1 = vec3(1.0, 0.0, 0.0);
uniform vec3 t2 = vec3(0.0, 0.0, 1.0);
uniform float cell = 3.0;
uniform float n = 64.0;
uniform float planet_r = 200.0;
uniform vec4 sea_col : source_color = vec4(0.12, 0.42, 0.54, 1.0);
uniform vec4 deep_col : source_color = vec4(0.05, 0.22, 0.37, 1.0);
uniform vec4 sky_col : source_color = vec4(0.4, 0.6, 0.9, 1.0);
uniform float light = 1.0;      // daylight and storm clouds (the water itself is drawn unlit)
varying float vis;
varying float depth;
varying vec2 flow;
varying vec3 wpos;
void vertex() {
	ivec2 ij = ivec2(UV + 0.5);
	vec4 f = texelFetch(flood, ij, 0);
	vec3 p = c + t1 * ((float(ij.x) + 0.5) * cell - n * cell * 0.5) + t2 * ((float(ij.y) + 0.5) * cell - n * cell * 0.5);
	vec3 up = normalize(p);
	vis = f.g > -1.5 ? 1.0 : 0.0;
	depth = max(f.g, 0.0);
	flow = f.ba;
	VERTEX = up * (planet_r + f.r + 0.015);
	wpos = VERTEX;
	NORMAL = up;
}
float h21(vec2 p) { uvec2 q = uvec2(ivec2(round(p))); uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u); h = (h ^ (h >> 16u)) * 2246822519u; h = h ^ (h >> 13u); return float(h & 16777215u) / 16777215.0; }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	if (vis < 0.15) { discard; }
	vec3 up = normalize(wpos);
	float speed = length(flow);
	vec3 fdir = t1 * flow.x + t2 * flow.y;
	vec2 q = vec2(dot(wpos, t1), dot(wpos, t2));
	vec2 adv = q - flow * TIME * 0.6;
	// churned, muddy water: turbulent ripples carried by the current
	float r1 = vn(adv * 1.7) ;
	float r2 = vn(adv * 4.3 + vec2(TIME * 0.7, 0.0));
	vec3 tilt = (t1 * (r1 - 0.5) + t2 * (r2 - 0.5)) * (0.35 + min(speed, 4.0) * 0.12);
	vec3 nrm = normalize(up + tilt);
	vec3 nv = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	float fr = 0.04 + 0.96 * pow(1.0 - clamp(dot(nv, VIEW), 0.0, 1.0), 5.0);
	vec3 mud = vec3(0.36, 0.31, 0.22);
	vec3 col = mix(sea_col.rgb, mud, clamp(0.35 + speed * 0.08, 0.0, 0.7));
	col = mix(col, deep_col.rgb, clamp(depth / 4.0, 0.0, 0.5));
	// foam: on the fast front, where the water is thin and quick, and in streaks in the current
	float front = smoothstep(0.6, 0.05, depth) * smoothstep(0.8, 3.0, speed);
	float streak = smoothstep(0.62, 0.8, vn(adv * vec2(0.9, 2.6)) ) * smoothstep(1.0, 4.0, speed);
	float foam = clamp(front * (0.5 + 0.5 * r2) + streak * 0.6, 0.0, 1.0);
	col = mix(col, sky_col.rgb * 0.9 + 0.1, fr * 0.35);
	col = mix(col, vec3(0.93, 0.94, 0.9), foam);
	ALBEDO = col * light;
	// thin sheets of water are see-through, deeper water is not
	ALPHA = clamp(0.35 + depth * 1.4 + foam * 0.5, 0.0, 0.94);
}
"""
