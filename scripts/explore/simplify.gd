class_name Simplify
extends RefCounted
## Lighter copies of a mesh for things further away: the engine's own mesh simplifier (the one
## the importer uses) takes away the triangles you would miss least. Made once per mesh.

static var _cache := {}


## The mesh with about `keep` (0 .. 1) of its triangles; the same mesh when it is light already
static func light(src: Mesh, keep := 0.3, at_least := 60) -> Mesh:
	var am := src as ArrayMesh
	if am == null:
		return src
	var key := "%d|%.2f" % [src.get_instance_id(), keep]
	if _cache.has(key):
		return _cache[key]
	var im := ImporterMesh.new()
	for s in am.get_surface_count():
		if am.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			_cache[key] = src
			return src
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, Geo.arrays(am, s), [], {}, am.surface_get_material(s), "", am.surface_get_format(s))
	im.generate_lods(60.0, 25.0, [])
	var out := ArrayMesh.new()
	var any := false
	for s in am.get_surface_count():
		var arr := Geo.arrays(am, s)
		var full: int = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var best := PackedInt32Array()
		for l in im.get_surface_lod_count(s):
			var ids := im.get_surface_lod_indices(s, l)
			if ids.size() >= at_least * 3 and (best.is_empty() or absf(ids.size() - full * keep) < absf(best.size() - full * keep)):
				best = ids
		if not best.is_empty() and best.size() < full * 0.9:
			arr[Mesh.ARRAY_INDEX] = best
			_compact(arr)
			any = true
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, am.surface_get_format(s) & (0x7 << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | 0x7 << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | 0x7 << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT | 0x7 << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT))
		out.surface_set_material(s, am.surface_get_material(s))
	_cache[key] = out if any else src
	return _cache[key]


## (Jan 2) Which triangles a mesh needs when it is small on the screen: about `keep` of them, as a list of its
## own points. Empty: it has so few that nothing can go
static func fewer(arr: Array, keep := 0.28, at_least := 24) -> PackedInt32Array:
	var nv := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var full := PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		full = arr[Mesh.ARRAY_INDEX]
	if full.is_empty():
		full = PackedInt32Array(range(nv))
	if full.size() < at_least * 6:
		return PackedInt32Array()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = arr[Mesh.ARRAY_VERTEX]
	a[Mesh.ARRAY_NORMAL] = arr[Mesh.ARRAY_NORMAL]
	a[Mesh.ARRAY_INDEX] = full
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(60.0, 25.0, [])
	var best := PackedInt32Array()
	for l in im.get_surface_lod_count(0):
		var ids := im.get_surface_lod_indices(0, l)
		if ids.size() >= at_least * 3 and ids.size() < full.size() * 0.75 and (best.is_empty() or absf(ids.size() - full.size() * keep) < absf(best.size() - full.size() * keep)):
			best = ids
	return best


## Drops the points no triangle uses any more
static func _compact(arr: Array) -> void:
	var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var cnt := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var map := PackedInt32Array()
	map.resize(cnt)
	map.fill(-1)
	var used := PackedInt32Array()
	for i in ids.size():
		var v := ids[i]
		if map[v] < 0:
			map[v] = used.size()
			used.append(v)
		ids[i] = map[v]
	for ch in Mesh.ARRAY_INDEX:
		var a: Variant = arr[ch]
		if a == null:
			continue
		var size: int = len(a)
		if size == 0:
			continue
		var per := size / cnt
		var b: Variant = a.duplicate()
		b.resize(used.size() * per)
		for i in used.size():
			for q in per:
				b[i * per + q] = a[used[i] * per + q]
		arr[ch] = b
	arr[Mesh.ARRAY_INDEX] = ids
