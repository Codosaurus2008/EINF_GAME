class_name Baked
## (Dec 25) What is always the same about a planet, worked out once and kept in art/planets: the ground
## seen from far away (216 pieces) and where every group of animals lives. (Made by tools/planet_bake.gd.)
## A few sample heights are kept with it: if the landscape has been changed since, it is not used and
## everything is worked out anew, as before.

const REV := 2                     # (raise it when the landscape is worked out differently)
static var off := false            # (while baking)
static var _last := ""
static var _data := {}


static func _samples(t: SphereTerrain) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for i in 24:
		var y := 1.0 - 2.0 * (i + 0.5) / 24.0
		var a := i * 2.39996
		var s := sqrt(1.0 - y * y)
		o.append(t.height(Vector3(cos(a) * s, y, sin(a) * s)))
	return o


## The planet's kept data ({} = none, or out of date)
static func of(pid: String, t: SphereTerrain) -> Dictionary:
	if off or not t.deform.is_empty():
		return {}
	if _last == pid:
		return _data
	_last = pid
	_data = {}
	var p := "res://art/planets/%s.res" % pid
	if ResourceLoader.exists(p):
		var r := load(p)
		var d: Dictionary = r.get_meta("d", {})
		var now := _samples(t)
		var was: PackedFloat32Array = d.get("check", PackedFloat32Array())
		var same := was.size() == now.size() and int(d.get("rev", 0)) == REV and int(d.get("species", 0)) == str(Biomes.planet_species(pid)).hash()
		for i in was.size():
			if same and absf(was[i] - now[i]) > 0.02:
				same = false
		if same:
			_data = d
		else:
			print("BAKED data of %s is out of date" % pid)
	return _data


static func save(w: SphereWorld) -> void:
	var faces: Array = []
	for ch: Dictionary in w.terrain_lod.chunks:
		faces.append([(ch["mi"] as MeshInstance3D).mesh, ch["hs"]])
	var pop: Array = []
	for g: Dictionary in w.population:
		pop.append([g["id"], g["home"], g["n"], g["seed"]])
	var r := Resource.new()
	r.set_meta("d", {"rev": REV, "check": _samples(w.terrain), "species": str(Biomes.planet_species(w.pid)).hash(), "faces": faces, "pop": pop, "feed": w.feed_points.slice(w.feed_from), "water": w.rivers_node.sheets if w.rivers_node else []})
	ResourceSaver.save(r, "res://art/planets/%s.res" % w.pid, ResourceSaver.FLAG_COMPRESS)
