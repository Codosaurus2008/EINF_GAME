class_name TerrainLOD
extends Node3D
## The planet's ground as 216 chunks (6 x 6 on each cube face). Chunks near the camera are built
## with fine cells (about 1 m, 0.5 m inside fresh craters), far ones coarse. Rebuilding happens a
## little every frame (nothing stalls). Each chunk has a skirt hanging down along its edges, so
## neighbours with different detail never show gaps.
## A crater rebuilds only the few chunks it touches - never the whole planet.

const PER_FACE := 6
const LEVELS := [6, 12, 24, 40, 64]       # cells along a chunk (Dec 21: finest 64, was 96 - the planets are small)

var terrain: SphereTerrain
var mat: Material
var chunks: Array = []          # {f, i, j, mi, level, centre, building}
var jobs: Array = []            # [chunk index, level, n, heights, rows done]
var viewer := Vector3.ZERO
var tick := 0.0
var size_m := 50.0              # chunk edge length (m)
var primed := false

## (Dec 26) A piece of ground being worked out on another processor core (it took 2 - 3 ms of every picture
## while you walked). Only the finished lists come back; the mesh is made of them here.
class Job:
	var ci := 0
	var level := 0
	var n := 0
	var f := 0
	var ii := 0
	var jj := 0
	var tr: SphereTerrain
	var hs := PackedFloat32Array()
	var arr: Array = []
	var stop := false
	var task := -1
var running: Array[Job] = []
var spare: Array[SphereTerrain] = []     # minds for the workers that are free
var version := 0                         # counts up with every piece that changes (the meadow looks at it)


func setup(t: SphereTerrain, material: Material, build_all := true) -> void:
	terrain = t
	mat = material
	size_m = t.radius * PI * 0.5 / PER_FACE
	for q: int in LEVELS:
		_indices(q)                      # (made here once: the workers only read them)
	for f in 6:
		for i in PER_FACE:
			for j in PER_FACE:
				var mi := MeshInstance3D.new()
				mi.material_override = mat
				add_child(mi)
				var c := _dir(f, i, j, 0.5, 0.5)
				var ch := {"f": f, "i": i, "j": j, "mi": mi, "level": -1, "centre": c * (t.radius + t.height(c)), "dirty": false}
				chunks.append(ch)
	if build_all:
		for f in 6:
			build_face(f)


func build_face(f: int) -> void:
	var kept: Array = Baked.of(terrain.pid, terrain).get("faces", [])
	if kept.size() == chunks.size():
		for q in PER_FACE * PER_FACE:
			var ci := f * PER_FACE * PER_FACE + q
			var ch: Dictionary = chunks[ci]
			var mi: MeshInstance3D = ch["mi"]
			mi.mesh = kept[ci][0]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ch["level"] = 0
			ch["hs"] = kept[ci][1]
			ch["n"] = LEVELS[0]
		return
	for k in PER_FACE * PER_FACE:
		_build_now(f * PER_FACE * PER_FACE + k, 0)


## Point on the unit sphere: chunk (i, j) of face f, (a, b) = 0 .. 1 inside the chunk
func _dir(f: int, i: int, j: int, a: float, b: float) -> Vector3:
	var u := -1.0 + 2.0 * (i + a) / PER_FACE
	var v := -1.0 + 2.0 * (j + b) / PER_FACE
	return terrain._cube_dir(f, u, v)


func _want(ci: int) -> int:
	var ch: Dictionary = chunks[ci]
	var c: Vector3 = ch["centre"]
	# distance to the chunk's nearest part (not its centre): the ground right next to you is
	# always fine, even at the edge of a chunk
	var d := maxf(0.0, c.distance_to(viewer) - size_m * 0.72)
	var s := size_m
	var lvl := 0
	if d < s * 0.45:
		lvl = 3
	elif d < s * 1.4:
		lvl = 2
	elif d < s * 3.8:
		lvl = 1
	# fresh craters get extra-fine cells close up
	if lvl == 3 and bool(ch.get("crater", false)) and d < s * 0.25:
		lvl = 4
	# hysteresis: keep the finer mesh a bit longer when walking away
	var cur := int(ch["level"])
	if cur > lvl:
		var lim: float = [INF, s * 3.8, s * 1.4, s * 0.45, s * 0.25][cur]
		if d < lim * 1.15:
			return cur
	return lvl


## The camera position (set every frame). The first time, the chunks around it are built at once.
var gentle := false              # the ground near you comes a little at a time (behind the film of a landing)
var first: Array = []            # these pieces of it are still missing


func update_viewer(p: Vector3) -> void:
	viewer = p
	if not primed and p.length() > 1.0:
		primed = true
		if gentle:
			# (all at once the picture stood still for more than a second)
			first = range(chunks.size()).filter(func(ci: int) -> bool: return _want(ci) >= 2)
			return
		for ci in chunks.size():
			var w := _want(ci)
			if w >= 2:
				_build_now(ci, w)


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("terrain_lod", _pt)


func _update_frame(delta: float) -> void:
	if terrain == null or not primed:
		return
	tick -= delta
	if tick <= 0.0:
		tick = 0.25
		_plan()
	_work()


## Is there still a coarse piece where you are going to land?
func busy() -> bool:
	while not first.is_empty() and (int(chunks[first[0]]["level"]) >= 2 or _want(first[0]) < 2):
		first.pop_front()
	return not first.is_empty() or not jobs.is_empty() or not running.is_empty()


## Which chunks need a different level (nearest first, finer first)
func _plan() -> void:
	var want: Array = []
	for ci in chunks.size():
		var ch: Dictionary = chunks[ci]
		if bool(ch.get("queued", false)):
			continue
		var w := _want(ci)
		if w != int(ch["level"]) or bool(ch["dirty"]):
			var cc: Vector3 = ch["centre"]
			var d := cc.distance_to(viewer)
			want.append([d - (500.0 if bool(ch["dirty"]) else 0.0), ci, w])
	want.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for e: Array in want:
		if jobs.size() >= 3:
			break
		var ci2 := int(e[1])
		var ch2: Dictionary = chunks[ci2]
		ch2["queued"] = true
		ch2["dirty"] = false
		var n: int = LEVELS[int(e[2])]
		var j := Job.new()
		j.ci = ci2
		j.level = int(e[2])
		j.n = n
		j.f = int(ch2["f"])
		j.ii = int(ch2["i"])
		j.jj = int(ch2["j"])
		jobs.append(j)


## Hands the waiting pieces to the workers and puts the finished ones into place: one at a time while you
## play (a big piece takes a millisecond to hand to the graphics chip), all of them while the planet loads
var work_us := 2800           # (more than 5000: the loading screen wants it as fast as it goes)


func _work() -> void:
	var loading := work_us > 5000
	var k := 0
	while k < running.size():
		var j := running[k]
		if not WorkerThreadPool.is_task_completed(j.task):
			k += 1
			continue
		WorkerThreadPool.wait_for_task_completion(j.task)
		running.remove_at(k)
		spare.append(j.tr)
		var ch: Dictionary = chunks[j.ci]
		ch["queued"] = false
		if j.stop or j.arr.is_empty():
			ch["dirty"] = true
			continue
		_put(j.ci, j.level, j.n, j.hs, j.arr)
		if jobs.is_empty() and not first.is_empty():
			tick = 0.0
		if not loading:
			break
	while not jobs.is_empty() and running.size() < (3 if loading else 1):
		var j2: Job = jobs.pop_front()
		j2.tr = spare.pop_back() if not spare.is_empty() else terrain.twin()
		j2.task = WorkerThreadPool.add_task(_build_job.bind(j2), loading, "ground")
		running.append(j2)


## (on another core)
func _build_job(j: Job) -> void:
	var g := j.n + 3
	var hs := PackedFloat32Array()
	var pos := PackedVector3Array()
	hs.resize(g * g)
	pos.resize(g * g)
	var rad := j.tr.radius
	for row in g:
		if j.stop:
			return
		for gi in g:
			var d := _dir(j.f, j.ii, j.jj, (gi - 1.0) / j.n, (row - 1.0) / j.n)
			var hh := j.tr.height(d)
			hs[row * g + gi] = hh
			pos[row * g + gi] = d * (rad + hh)
	var mb := _mesh_begin(j.tr, j.f, j.ii, j.jj, j.n, hs, pos)
	while int(mb["row"]) < j.n + 1:
		if j.stop:
			return
		_mesh_row(mb)
	j.hs = hs
	j.arr = _arrays(mb)


## Nobody works on the ground any more when this returns: before a crater changes the lists, and before the
## planet is left
func hold() -> void:
	for j in running:
		j.stop = true
	for j in running:
		WorkerThreadPool.wait_for_task_completion(j.task)
		(chunks[j.ci] as Dictionary)["queued"] = false
		(chunks[j.ci] as Dictionary)["dirty"] = true
		spare.append(j.tr)
	running.clear()


func _exit_tree() -> void:
	hold()


func _build_now(ci: int, level: int) -> void:
	var ch: Dictionary = chunks[ci]
	var n: int = LEVELS[level]
	var g := n + 3
	var hs := PackedFloat32Array()
	hs.resize(g * g)
	for row in g:
		for gi in g:
			hs[row * g + gi] = terrain.height(_dir(int(ch["f"]), int(ch["i"]), int(ch["j"]), (gi - 1.0) / n, (row - 1.0) / n))
	_commit(ci, level, n, hs)


## Builds the chunk's mesh from its height grid (index = row * (n + 3) + column, border included)
func _commit(ci: int, level: int, n: int, hs: PackedFloat32Array) -> void:
	var ch: Dictionary = chunks[ci]
	var mb := _mesh_begin(terrain, int(ch["f"]), int(ch["i"]), int(ch["j"]), n, hs)
	while int(mb["row"]) < n + 1:
		_mesh_row(mb)
	_put(ci, level, n, hs, _arrays(mb))


func _mesh_begin(tr: SphereTerrain, f: int, ii: int, jj: int, n: int, hs: PackedFloat32Array, given := PackedVector3Array()) -> Dictionary:
	var g := n + 3
	var r := tr.radius
	var pos := given
	if pos.size() != g * g:
		pos = PackedVector3Array()
		pos.resize(g * g)
		for row in g:
			for gi in g:
				var d := _dir(f, ii, jj, (gi - 1.0) / n, (row - 1.0) / n)
				pos[row * g + gi] = d * (r + hs[row * g + gi])
	var n1 := n + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(n1 * n1)
	norms.resize(n1 * n1)
	cols.resize(n1 * n1)
	uvs.resize(n1 * n1)
	var uv2s := PackedVector2Array()
	uv2s.resize(n1 * n1)
	return {"tr": tr, "uv2s": uv2s, "ii": ii, "jj": jj, "n": n, "hs": hs, "pos": pos, "verts": verts, "norms": norms, "cols": cols, "uvs": uvs, "row": 0}


## One row of vertices: position, normal, colour
func _mesh_row(mb: Dictionary) -> void:
	var tr: SphereTerrain = mb["tr"]
	var n := int(mb["n"])
	var n1 := n + 1
	var g := n + 3
	var row := int(mb["row"])
	var pos: PackedVector3Array = mb["pos"]
	var hs: PackedFloat32Array = mb["hs"]
	var verts: PackedVector3Array = mb["verts"]
	var norms: PackedVector3Array = mb["norms"]
	var cols: PackedColorArray = mb["cols"]
	var uvs: PackedVector2Array = mb["uvs"]
	# drop the dictionary's references first, so writing below doesn't copy the whole arrays
	mb["verts"] = null
	mb["norms"] = null
	mb["cols"] = null
	mb["uvs"] = null
	var uv2s: PackedVector2Array = mb["uv2s"]
	mb["uv2s"] = null
	var fst := size_m / n
	var fu0 := float(int(mb["ii"])) * size_m
	var fv0 := float(int(mb["jj"])) * size_m + row * fst
	for gi in n1:
		var k := (row + 1) * g + gi + 1
		var p := pos[k]
		var px := pos[k + 1] - pos[k - 1]
		var pz := pos[k + g] - pos[k - g]
		var nrm := px.cross(pz).normalized()
		var d := p.normalized()
		if nrm.dot(d) < 0.0:
			nrm = -nrm
		var o := row * n1 + gi
		verts[o] = p
		norms[o] = nrm
		cols[o] = tr.vertex_color(d, hs[k], 1.0 - nrm.dot(d))
		# (UV.y = 1: a dry hollow below sea level - a crater the sea can't reach - no sea look)
		# (UV.x: how much is grown over; UV2: metres along the cube face, for the ground pictures)
		uvs[o] = Vector2(tr.veg_out, 1.0 if tr.dry_hollow(d, hs[k]) else 0.0)
		uv2s[o] = Vector2(fu0 + gi * fst, fv0)
	# (packed arrays are copied on assignment: put them back)
	mb["verts"] = verts
	mb["norms"] = norms
	mb["cols"] = cols
	mb["uvs"] = uvs
	mb["uv2s"] = uv2s
	mb["row"] = row + 1


## The finished lists of a piece, with its skirts
func _arrays(mb: Dictionary) -> Array:
	var n := int(mb["n"])
	var n1 := n + 1
	var verts: PackedVector3Array = mb["verts"]
	var norms: PackedVector3Array = mb["norms"]
	var cols: PackedColorArray = mb["cols"]
	var uvs: PackedVector2Array = mb["uvs"]
	var uv2s: PackedVector2Array = mb["uv2s"]
	# the triangle list only depends on the detail level: made once, then reused
	var idx := _indices(n)
	# skirts: a strip hanging down along every edge, hides cracks between different detail levels
	var skirt := size_m / n * 0.9 + 0.4
	for e: PackedInt32Array in _edges(n):
		for q in n1:
			var vi := e[q]
			var p2 := verts[vi]
			verts.append(p2 - p2.normalized() * skirt)
			norms.append(norms[vi])
			cols.append(cols[vi].darkened(0.2))
			uvs.append(uvs[vi])
			uv2s.append(uv2s[vi])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


func _put(ci: int, level: int, n: int, hs: PackedFloat32Array, arr: Array) -> void:
	var ch: Dictionary = chunks[ci]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi: MeshInstance3D = ch["mi"]
	mi.mesh = mesh
	# far, coarse chunks don't need to cast shadows
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ch["level"] = level
	ch["hs"] = hs
	ch["n"] = n
	version += 1
	var c3 := _dir(int(ch["f"]), int(ch["i"]), int(ch["j"]), 0.5, 0.5)
	ch["centre"] = c3 * (terrain.radius + terrain.height(c3))


static var _idx_cache := {}
static var _edge_cache := {}


## The four edges of a chunk (vertex numbers along the first row, last row, first and last column)
static func _edges(n: int) -> Array:
	if not _edge_cache.has(n):
		var n1 := n + 1
		var e0 := PackedInt32Array()
		var e1 := PackedInt32Array()
		var e2 := PackedInt32Array()
		var e3 := PackedInt32Array()
		for q in n1:
			e0.append(q)
			e1.append(n * n1 + q)
			e2.append(q * n1)
			e3.append(q * n1 + n)
		_edge_cache[n] = [e0, e1, e2, e3]
	return _edge_cache[n]


## Triangles of a chunk with n x n cells, including its four skirts (skirt vertices follow the
## grid's (n + 1)² vertices, n + 1 per edge, in the order of _edges)
static func _indices(n: int) -> PackedInt32Array:
	if _idx_cache.has(n):
		return _idx_cache[n]
	var n1 := n + 1
	var idx := PackedInt32Array()
	for row in n:
		for gi in n:
			var a := row * n1 + gi
			var b := a + 1
			var c := a + n1
			var dd := c + 1
			idx.append_array(PackedInt32Array([a, c, b, b, c, dd]))
	var base := n1 * n1
	for e: PackedInt32Array in _edges(n):
		for q in n:
			var a2 := e[q]
			var b2 := e[q + 1]
			var c2 := base + q
			var d2 := base + q + 1
			# both windings: the skirt is visible from either side
			idx.append_array(PackedInt32Array([a2, b2, c2, b2, d2, c2, a2, c2, b2, b2, c2, d2]))
		base += n1
	_idx_cache[n] = idx
	return idx


## After a crater: rebuild only the chunks it touches (first in line)
func refresh(dir: Vector3, reach: float) -> void:
	var nearest := -1
	var best := INF
	for ci in chunks.size():
		var ch: Dictionary = chunks[ci]
		# any chunk whose area may include the crater: rebuilt first, finer close up
		var c: Vector3 = ch["centre"]
		var ang := c.normalized().angle_to(dir.normalized()) * terrain.radius
		if ang < size_m * 0.75 + reach:
			ch["crater"] = true
			ch["dirty"] = true
			if ang < best:
				best = ang
				nearest = ci
	# every drawn chunk the crater reaches is rebuilt at once (at least medium detail), so the
	# drawn ground - which walking and the capsule stand on - and the height function agree from
	# the first frame; the fine version follows over the next frames
	for ci2 in chunks.size():
		var ch2: Dictionary = chunks[ci2]
		if not bool(ch2.get("crater", false)) or not bool(ch2["dirty"]) or int(ch2["level"]) < 0:
			continue
		var c2: Vector3 = ch2["centre"]
		if c2.normalized().angle_to(dir.normalized()) * terrain.radius < size_m * 0.75 + reach:
			_build_now(ci2, clampi(int(ch2["level"]), 2, 3))
	if nearest >= 0 and int(chunks[nearest]["level"]) < 0:
		_build_now(nearest, 2)
	tick = 0.0


# ================================================================== the drawn surface
## Height of the ground exactly as it is drawn right now (the same triangles as the mesh, at
## the chunk's current detail level). Walking uses this, so you never sink into the visible
## ground or float above it, whatever detail the chunk has. -INF if not known.
func surface_height(dir: Vector3) -> float:
	var fuv := cube_uv(dir)
	var f := int(fuv.x)
	var a := (fuv.y + 1.0) * 0.5 * PER_FACE
	var b := (fuv.z + 1.0) * 0.5 * PER_FACE
	var i := clampi(int(a), 0, PER_FACE - 1)
	var j := clampi(int(b), 0, PER_FACE - 1)
	var ch: Dictionary = chunks[(f * PER_FACE + i) * PER_FACE + j]
	if not ch.has("hs"):
		return -INF
	var hs: PackedFloat32Array = ch["hs"]
	var n := int(ch["n"])
	var g := n + 3
	var x := clampf((a - i) * n, 0.0, n - 0.0001)
	var y := clampf((b - j) * n, 0.0, n - 0.0001)
	var gi := int(x)
	var row := int(y)
	var fu := x - gi
	var fv := y - row
	var k := (row + 1) * g + gi + 1
	var ha := hs[k]
	var hb := hs[k + 1]
	var hc := hs[k + g]
	var hd := hs[k + g + 1]
	# the mesh splits every cell into the triangles (a, c, b) and (b, c, d)
	if fu + fv <= 1.0:
		return ha + fu * (hb - ha) + fv * (hc - ha)
	return hd + (1.0 - fu) * (hc - hd) + (1.0 - fv) * (hb - hd)


## Cube face and face coordinates (u, v in -1 .. 1) of a direction: the exact inverse of
## SphereTerrain._cube_dir (first guess per face, then a few Newton steps)
func cube_uv(dir: Vector3) -> Vector3:
	var d := dir.normalized()
	var ax := absf(d.x)
	var ay := absf(d.y)
	var az := absf(d.z)
	var f := 0
	var u := 0.0
	var v := 0.0
	if ax >= ay and ax >= az:
		if d.x > 0.0:
			f = 0
			u = -d.z / d.x
			v = d.y / d.x
		else:
			f = 1
			u = d.z / -d.x
			v = d.y / -d.x
	elif ay >= az:
		if d.y > 0.0:
			f = 2
			u = d.x / d.y
			v = -d.z / d.y
		else:
			f = 3
			u = d.x / -d.y
			v = d.z / -d.y
	elif d.z > 0.0:
		f = 4
		u = d.x / d.z
		v = d.y / d.z
	else:
		f = 5
		u = d.x / d.z
		v = -d.y / d.z
	var e := 0.0001
	for it in 4:
		var f0 := terrain._cube_dir(f, u, v)
		var du := (terrain._cube_dir(f, u + e, v) - f0) / e
		var dv := (terrain._cube_dir(f, u, v + e) - f0) / e
		var r := d - f0
		var a11 := du.dot(du)
		var a12 := du.dot(dv)
		var a22 := dv.dot(dv)
		var b1 := du.dot(r)
		var b2 := dv.dot(r)
		var det := a11 * a22 - a12 * a12
		if absf(det) < 1e-12:
			break
		u = clampf(u + (a22 * b1 - a12 * b2) / det, -1.0, 1.0)
		v = clampf(v + (a11 * b2 - a12 * b1) / det, -1.0, 1.0)
	return Vector3(f, u, v)


## Triangles drawn by the near chunks (for the F3 meter)
func level_counts() -> Array:
	var counts := [0, 0, 0, 0, 0]
	for ch: Dictionary in chunks:
		var l := int(ch["level"])
		if l >= 0:
			counts[l] += 1
	return counts
