class_name Geo
## (Dec 25) The points of a mesh that was just made in a script are still known here: asking the
## graphics chip for them again (surface_get_arrays) makes it stop and finish everything first, and
## while a planet is being built that happened thousands of times.

static var asked := 0                 # how often the graphics chip had to be asked (for the log)
static var asked_us := 0


## The points of a surface
static func arrays(m: Mesh, si := 0) -> Array:
	if si == 0 and m.has_meta("geo"):
		return (m.get_meta("geo") as Array).duplicate()
	if m is PrimitiveMesh:
		return (m as PrimitiveMesh).get_mesh_arrays()
	var t0 := Time.get_ticks_usec()
	var a := m.surface_get_arrays(si)
	asked += 1
	asked_us += Time.get_ticks_usec() - t0
	return a


## Remembers the points a mesh was made of (only for small pieces that go into bigger ones)
static func keep(m: ArrayMesh, a: Array) -> ArrayMesh:
	if a[Mesh.ARRAY_VERTEX] is PackedVector3Array and (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() < 6000:
		m.set_meta("geo", a)
	return m


## Many small meshes as one: parts = [[mesh, its place], ...] (the first one decides what the points carry)
static func merge(parts: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var ix := PackedInt32Array()
	var first: Array = []
	for p: Array in parts:
		var a := arrays(p[0])
		var xf: Transform3D = p[1]
		if first.is_empty():
			first = a
		var mv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var base := v.size()
		var k := mv.size()
		v.append_array(xf * mv)
		if first[Mesh.ARRAY_NORMAL] != null:
			if a[Mesh.ARRAY_NORMAL] != null:
				n.append_array(Transform3D(xf.basis, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			else:
				n.resize(base + k)
		if first[Mesh.ARRAY_COLOR] != null:
			if a[Mesh.ARRAY_COLOR] != null:
				c.append_array(a[Mesh.ARRAY_COLOR])
			else:
				c.resize(base + k)
		if first[Mesh.ARRAY_TEX_UV] != null:
			if a[Mesh.ARRAY_TEX_UV] != null:
				u.append_array(a[Mesh.ARRAY_TEX_UV])
			else:
				u.resize(base + k)
		if first[Mesh.ARRAY_TEX_UV2] != null:
			if a[Mesh.ARRAY_TEX_UV2] != null:
				u2.append_array(a[Mesh.ARRAY_TEX_UV2])
			else:
				u2.resize(base + k)
		var at := ix.size()
		if a[Mesh.ARRAY_INDEX] != null and (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			var mi: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			ix.append_array(mi)
			if base > 0:
				for i in range(at, ix.size()):
					ix[i] += base
		else:
			ix.resize(at + k)
			for i in k:
				ix[at + i] = base + i
	var o := []
	o.resize(Mesh.ARRAY_MAX)
	o[Mesh.ARRAY_VERTEX] = v
	o[Mesh.ARRAY_NORMAL] = n if not n.is_empty() else null
	o[Mesh.ARRAY_COLOR] = c if not c.is_empty() else null
	o[Mesh.ARRAY_TEX_UV] = u if not u.is_empty() else null
	o[Mesh.ARRAY_TEX_UV2] = u2 if not u2.is_empty() else null
	o[Mesh.ARRAY_INDEX] = ix
	return o


## The same shape with its other side out (crystals are drawn from both sides; as metal they need it right)
static func turned(m: Mesh) -> ArrayMesh:
	var a := arrays(m).duplicate()
	var n: PackedVector3Array = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for i in n.size():
		n[i] = -n[i]
	a[Mesh.ARRAY_NORMAL] = n
	var idx := PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] != null:
		idx = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	else:
		idx = PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
	for q in range(0, idx.size() - 2, 3):
		var k := idx[q + 1]
		idx[q + 1] = idx[q + 2]
		idx[q + 2] = k
	a[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return keep(out, a)
