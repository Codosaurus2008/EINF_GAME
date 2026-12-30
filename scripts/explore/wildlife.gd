class_name Wildlife
extends Interactable
## A native animal on a round planet: built from simple shapes (body plan from Biomes.SPECIES),
## wanders around its habitat, idles, reacts to the player's capsule (curious ones come and look,
## shy ones keep away). "Up" is always away from the planet centre.
## Later: feeding, helping, quests - add them in interact() / the ExploreScreen window.

var species_id := ""
var sp: Dictionary
var world: SphereWorld
var plan := "walker"
var size := 1.0
## final animal size: species size number x 0.3 (was 0.125 - they were hardly visible);
## most are 15-70 cm, giants 1-2 m (the explorer is 60 cm)
const SCALE := 0.3
var speed := 1.0
var home := Vector3.ZERO
var target := Vector3.ZERO
var state := "idle"
var timer := 0.0
var t := 0.0
var heading := Vector3.FORWARD      # where it faces, along the ground
var moving := 0.0               # 0..1, smoothed, drives the walk animation
var rng := RandomNumberGenerator.new()

var body: Node3D                # turns with the animal
var bob: Node3D                 # moves up/down (breathing, hopping)
var legs: Array = []            # [pivot, phase offset]
var wings: Array = []
var tendrils: Array = []
var ears: Array = []
var tail: Node3D
var head: Node3D
var hop := 0.0                  # hop progress 0..1
var fly_angle := 0.0
var fly_radius := 8.0
var lod_skip := 0
var lod_dt := 0.0
var swim_depth := 0.5           # sea animals: current depth under the surface
var swim_goal := 0.5
var leap := -1.0                # swimmer jump progress (-1 = swimming)
var want_feed := false          # walking to a plant / the water to eat or drink
var idle_mode := ""             # while standing: look (around), graze (eat), rest
var held := false               # carried by the player (position set by the ExploreScreen)
var segs: Array = []            # crawler body segments
var organs: Array = []          # glowing inner parts that pulse
var eyes: Array = []            # blink and look around
var genes: Dictionary = {}      # xenobiology body plan (Xeno)
var loc := ""                   # how a "xeno" species moves
var leader: Wildlife = null     # swarm animals follow their leader
var swarm_off := Vector3.ZERO
var submerged := 0.0            # burrowers: 0 = out, 1 = under the ground
var burrow_t := 0.0
var climb_c := Vector3.ZERO     # climbers: foot of the tree / spire they climb
var climb_r := 0.0
var climb_h := 0.0
var climb_a := 0.0
var climb_goal := 2.0
var custom_basis := false
var check_t := 0.0
var blink_t := 2.0
var feed_goal := false
# personality: every animal of a species reacts a little differently
var bold := 0.5                 # 0 very shy (runs early) .. 1 bold (comes close, investigates)
var partner: Wildlife = null    # a member of its own kind it is going to / greeting
var heard_t := -100.0
var variant := 0                # colouring (species with "variants")
var water_lift := 0.0           # amphibians: swimming at the surface of the water
var swim_k := 0.0               # 0 on land .. 1 swimming
var lie_k := 0.0                # lying down (capybaras)
var sit_k := 0.0           # last noise it reacted to (world time)

static var _skins := {}

var fauna: FaunaModel = null     # (Dec 23) the sculpted model of this species (Fauna), if there is one
var skel: Skeleton3D = null
var gait_t := 0.0                # how far along it is in its steps
var graze_k := 0.0
var look_k := 0.0
var rest_k := 0.0
var sits := false             # rests sitting instead of lying
var _last_p := Vector3.ZERO
var _pace := 0.0
var solid_as: Array = []         # its body on the ground (Crowd)
var jam := 0.0                   # so long it has been walking against somebody
var shy_k := 0.0                 # rooted ones duck when you come close


func setup(id: String, w: SphereWorld, pos: Vector3, seed_value: int) -> void:
	species_id = id
	sp = Biomes.species(id)
	world = w
	plan = sp["plan"]
	size = float(sp["size"]) * SCALE
	speed = float(sp["speed"]) * 0.6
	title = sp["name"]
	key = "animal:" + id
	reach = 1.2
	rng.seed = seed_value
	bold = clampf(rng.randfn(0.5, 0.22) + (0.15 if bool(sp.get("curious", false)) else 0.0) + (0.2 if bool(sp.get("predator", false)) else 0.0), 0.0, 1.0)
	temper = Nature.temper(id, sp)
	home = pos
	position = pos
	_vp = pos
	target = pos
	basis = SphereTerrain.surface_basis(pos.normalized(), rng.randf() * TAU)
	heading = basis.z
	fly_angle = rng.randf() * TAU
	fly_radius = rng.randf_range(2.0, 4.5) * (1.0 + float(sp["size"]) * 0.3)
	timer = rng.randf_range(0.0, 3.0)
	# the body is the same for every animal of a species (its merged meshes are shared, see
	# _merge_parts); behaviour stays individual
	rng.seed = hash(id) + 11
	# some species come in a few colourings (built once each, shared)
	variant = posmod(seed_value, int(sp.get("variants", 1)))
	rng.seed = hash(id) + 11 + variant * 7919
	var pk := "%s|%d" % [id, variant]
	fauna = Fauna.wild(id, variant)
	if fauna != null:
		_from_fauna()
	elif _protos.has(pk):
		_from_proto(_protos[pk])
	else:
		var before := _vars()
		_build()
		_merge_parts()
		_make_proto(pk, before)
	rng.seed = seed_value + 977
	# individual size
	if sp.has("size_var"):
		var k := 1.0 + rng.randf_range(-1.0, 1.0) * float(sp["size_var"])
		body.scale = Vector3.ONE * k
		size *= k
	_limit_view()


## Animals were 80 % of all draw calls (each one 6-10 meshes, 100+ alive): small ones are now
## only drawn up to ~25 m, big ones up to ~60 m (fading out). On the small planets the ground
## curves away after 20-40 m anyway, and fog hides the rest.
func _limit_view() -> void:
	var far := clampf(24.0 + size * 13.0, 30.0, 64.0)        # (Dec 27: small ones vanished 22 m away)
	var small := size < 1.2
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.name == "fur_mid" or g.name == "fur_far":
			continue                               # (see "fur")
		# (Dec 21) small animals cast no shadow: the shadow pass drew every one of them again
		# (Dec 26) ... except the one you ride or hold and the nearest few, see set_shade
		if small and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_casters.append(g)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = far
		g.visibility_range_end_margin = 4.0
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if fauna != null:
			if g.name == "fur":
				# (Dec 26) every single hair only from close up, then every second, then every fourth
				# (Dec 27: each where a hair is about as wide as a pixel - and the capybaras keep their coat as
				# far as you can see them)
				var last := far if fauna.meta.has("coat") else clampf(7.0 + size * 9.0, 9.0, 24.0)
				var steps := [clampf(3.2 + size * 3.6, 4.5, 9.0), clampf(6.5 + size * 7.5, 9.0, 17.0), last]
				var a := 0.0
				var coats: Array = [g, g.get_parent().get_node_or_null("fur_mid"), g.get_parent().get_node_or_null("fur_far")]
				for q in 3:
					var c := coats[q] as GeometryInstance3D
					if c == null:
						continue
					c.visibility_range_begin = a
					c.visibility_range_end = steps[q] if q < 2 and coats[q + 1] != null else last
					c.visibility_range_begin_margin = 0.0
					c.visibility_range_end_margin = 0.0
					a = c.visibility_range_end
			continue
		# small details (eyes, claws, ...) stop earlier still
		if g is MeshInstance3D and (g as MeshInstance3D).get_aabb().get_longest_axis_size() < size * 0.12:
			g.visibility_range_end = far * 0.45


## Small animals: does it throw a shadow? (the big ones always do)
var _casters: Array[GeometryInstance3D] = []
var shade := false
func set_shade(on: bool) -> void:
	if on == shade:
		return
	shade = on
	for g: GeometryInstance3D in _casters:
		if is_instance_valid(g):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func small_one() -> bool:
	return not _casters.is_empty()


func prompt() -> String:
	return "Observe " + title


func interact(screen: Node) -> void:
	screen.call("open_animal", self)


# ================================================================== looks
func _mat(c: Color, glow := false, energy := 1.2) -> StandardMaterial3D:
	if glow:
		return WorldProps.std(_fur(c), 0.6, 0.0, c, energy * (0.6 if c.get_luminance() > 0.6 else 0.85))
	return skin(_fur(c))


## White fur reflects half of the light, not all of it: pale animals stay round in full sun
static func _fur(c: Color) -> Color:
	var l := c.srgb_to_linear()
	var y := l.get_luminance()
	if y <= 0.42:
		return c
	var k := (0.42 + (y - 0.42) * 0.25) / y
	return Color(Color(l.r * k, l.g * k, l.b * k).linear_to_srgb(), c.a)


## Skin with fine scales / fur pattern and small bumps (instead of plain colour)
static func skin(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if _skins.has(key):
		return _skins[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.08
	n.fractal_octaves = 2
	var g := Gradient.new()
	g.set_color(0, Color(0.62, 0.62, 0.62))
	g.set_color(1, Color(1.08, 1.08, 1.08))
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.noise = n
	tex.color_ramp = g
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.noise = n
	nt.as_normal_map = true
	nt.bump_strength = 4.0
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.albedo_texture = tex
	m.normal_enabled = true
	m.normal_texture = nt
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(3.0, 3.0, 3.0)
	m.roughness = 0.7
	m.rim_enabled = true
	m.rim = 0.25
	_skins[key] = m
	return m


func _build() -> void:
	body = Node3D.new()
	add_child(body)
	bob = Node3D.new()
	body.add_child(bob)
	var col: Color = sp["color"]
	var acc: Color = sp["accent"]
	var glow := bool(sp.get("glow", false))
	var s := size
	if sp.has("model"):
		match str(sp["model"]):
			"giant_fly":
				_build_giant_fly(col, acc, s)
			"woolly_giant":
				_build_woolly_giant(col, acc, s)
			"twin_giraffe":
				_build_twin_giraffe(col, acc, s)
			"sail_elephant":
				_build_sail_elephant(col, acc, s)
			"sea_cow":
				_build_sea_cow(col, acc, s, false)
			"mer_cow":
				_build_sea_cow(col, acc, s, true)
			"shell_rabbit":
				_build_shell_rabbit(col, acc, s)
			"bubble_bunny":
				_build_bubble_bunny(col, acc, s)
			"odd_frog":
				_build_frog(col, acc, s)
			"baboon":
				_build_baboon(col, acc, s)
			"toucan":
				_build_toucan(col, acc, s)
			"capybara":
				_build_capybara(col, acc, s)
			"goose":
				_build_goose(col, acc, s)
			"dolphin":
				_build_dolphin(col, acc, s)
			"sea_turtle":
				_build_sea_turtle(col, acc, s)
			"reef_fish":
				_build_reef_fish(col, acc, s)
			"beast":
				_build_beast(col, acc, s)
		add_hitbox(maxf(0.5, s * 0.9), Vector3(0, s * 0.6, 0))
		return
	match plan:
		"walker":
			_build_walker(col, acc, glow, s)
		"hopper":
			_build_hopper(col, acc, glow, s)
		"floater":
			_build_floater(col, acc, s)
		"flyer":
			_build_flyer(col, acc, glow, s)
		"swimmer":
			_build_swimmer(col, acc, s)
		"crawler":
			_build_crawler(col, acc, glow, s)
		"gasbag":
			_build_gasbag(col, acc, s)
		"tripod":
			_build_tripod(col, acc, glow, s)
		"skimmer":
			_build_skimmer(col, acc, glow, s)
		"jelly":
			_build_jelly(col, acc, s)
		"xeno":
			genes = sp.get("genes", {})
			loc = str(genes.get("loc", "legs"))
			Xeno.build(self, species_id, genes, s, rng)
	add_hitbox(maxf(0.5, s * 0.9), Vector3(0, s * 0.6, 0))


## The sculpted animal: one skin on a skeleton
func _from_fauna() -> void:
	body = Node3D.new()
	add_child(body)
	bob = Node3D.new()
	body.add_child(bob)
	skel = Fauna.build(fauna, bob, size, true)
	if plan == "xeno":
		genes = sp.get("genes", {})
		loc = str(genes.get("loc", "legs"))
	add_hitbox(maxf(0.5, size * 0.9), Vector3(0, size * 0.6, 0))


## Standing or walking on the ground (not flying, swimming, carried or in the middle of a jump)
func on_ground() -> bool:
	if held or swim_k > 0.3 or hop > 0.0:
		return false
	return plan in ["walker", "hopper", "crawler", "tripod"] or (plan == "xeno" and loc in ["legs", "radial", "crawl", "burrow", "climb", "sessile"])


## Behind the camera (and not right beside you): its bones needn't move
static var _cam_frame := -1
static var _cam_pos := Vector3.ZERO
static var _cam_fwd := Vector3.FORWARD
func out_of_sight() -> bool:
	if ridden or held:
		return false
	var f := Engine.get_process_frames()
	if f != _cam_frame:
		_cam_frame = f
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return false
		_cam_pos = cam.global_position
		_cam_fwd = -cam.global_basis.z
	var to := global_position - _cam_pos
	var d := to.length()
	return d > 4.0 + size * 2.0 and to.dot(_cam_fwd) < d * 0.45


## How fast it really moves over the ground (m/s) - its steps follow this
func pace_now() -> float:
	return _pace


# ================================================================== built once per species
## Building an animal from its many shapes took 20-35 ms - a visible stutter each time one
## appeared. The body is the same for every animal of a species (and colouring), so it is built
## once; every further animal gets a copy of it (a few ms): its parts, the references to its
## moving parts (legs, head, eyes ...) and the settings the build made.
static var _protos := {}         # "species|variant" -> {"body", "refs", "vals", "metas"}


func _vars() -> Dictionary:
	var d := {}
	for pr: Dictionary in get_script().get_script_property_list():
		if int(pr["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = get(pr["name"])
			if not (v is Object) and not (v is Array) and not (v is Dictionary):
				d[pr["name"]] = v
	return d


## v with every node of the body replaced by its path in the body (and back with _dec)
func _enc(v: Variant) -> Variant:
	if v is Node:
		var n := v as Node
		if n == body:
			return {"np": NodePath(".")}
		if body.is_ancestor_of(n):
			return {"np": body.get_path_to(n)}
		return null
	if v is Array:
		var out: Array = []
		var any := false
		for x: Variant in v:
			var e: Variant = _enc(x)
			if e == null and (x is Object):
				return null
			if e != null:
				any = true
			out.append(e if e != null else {"raw": x})
		return out if any else null
	return null


static func _dec(e: Variant, root: Node) -> Variant:
	if e is Dictionary:
		var d: Dictionary = e
		if d.has("np"):
			return root.get_node_or_null(d["np"])
		return d.get("raw")
	if e is Array:
		var out: Array = []
		for x: Variant in e:
			out.append(_dec(x, root))
		return out
	return e


func _make_proto(pk: String, before: Dictionary) -> void:
	# (only animals whose whole body hangs under `body`, plus the hitbox)
	for c in get_children():
		if c != body and not (c is StaticBody3D):
			return
	# (fixed names for all parts: a copy gives automatic names like "@Node3D@6481" new numbers,
	# and the references below are paths by name)
	var counter: Array = [0]
	_name_parts(body, counter)
	var pr := {"refs": {}, "vals": {}, "metas": {}}
	for p2: Dictionary in get_script().get_script_property_list():
		if not (int(p2["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var nm: String = p2["name"]
		var v: Variant = get(nm)
		if v is Node or v is Array:
			var e: Variant = _enc(v)
			if e != null:
				pr["refs"][nm] = e
			elif v is Array and not (v as Array).is_empty() and not _has_obj(v):
				pr["vals"][nm] = (v as Array).duplicate(true)
		elif not (v is Object) and not (v is Dictionary):
			if not before.has(nm) or before[nm] != v:
				pr["vals"][nm] = v
	for m: StringName in get_meta_list():
		var e2: Variant = _enc(get_meta(m))
		if e2 != null:
			pr["metas"][m] = e2
	pr["body"] = body.duplicate()
	_protos[pk] = pr


static func _name_parts(n: Node, counter: Array) -> void:
	for c in n.get_children():
		c.name = "p%d" % int(counter[0])
		counter[0] = int(counter[0]) + 1
		_name_parts(c, counter)


static func _has_obj(v: Variant) -> bool:
	if v is Object:
		return true
	if v is Array:
		for x: Variant in v:
			if _has_obj(x):
				return true
	return false


func _from_proto(pr: Dictionary) -> void:
	body = (pr["body"] as Node3D).duplicate()
	add_child(body)
	for nm: String in pr["refs"]:
		set(nm, _dec(pr["refs"][nm], body))
	for nm2: String in pr["vals"]:
		var v2: Variant = pr["vals"][nm2]
		set(nm2, (v2 as Array).duplicate(true) if v2 is Array else v2)
	for m: StringName in pr["metas"]:
		set_meta(m, _dec(pr["metas"][m], body))
	if plan == "xeno":
		genes = sp.get("genes", {})
	add_hitbox(maxf(0.5, size * 0.9), Vector3(0, size * 0.6, 0))


# ================================================================== fewer draw calls
## An animal is built from many small shapes. Shapes that sit on the same moving part (body,
## leg, wing, head ...) and share a material become one mesh - an animal then costs a handful
## of draw calls instead of dozens. Parts that animate on their own (glowing organs, segments,
## the mouth) stay separate. The merged meshes are kept per species and shared.
static var _merged := {}         # "species|group number" -> ArrayMesh


func _merge_parts() -> void:
	var keep := {}
	for o: Array in organs:
		keep[(o[0] as Node).get_instance_id()] = true
	for sg in segs:
		keep[(sg as Node).get_instance_id()] = true
	for m: String in ["mouth", "core"]:
		var mn = get_meta(m) if has_meta(m) else null
		if mn is Node:
			keep[(mn as Node).get_instance_id()] = true
	var counter: Array = [0]
	_merge_under(self, keep, counter)


func _merge_under(n: Node, keep: Dictionary, counter: Array) -> void:
	var groups := {}
	var order: Array = []
	for c in n.get_children():
		var mi := c as MeshInstance3D
		if mi and mi.get_child_count() == 0 and mi.mesh and mi.material_override and mi.visible \
				and not keep.has(mi.get_instance_id()) and mi.mesh.get_surface_count() == 1 \
				and absf(mi.transform.basis.determinant()) > 1e-9:
			var gk := "%d|%s" % [mi.material_override.get_instance_id(), "p" if mi.mesh is PrimitiveMesh else str(mi.mesh.get_instance_id())]
			if not groups.has(gk):
				groups[gk] = []
				order.append(gk)
			var grp: Array = groups[gk]
			grp.append(mi)
		elif c is Node3D and not (c is CollisionObject3D):
			_merge_under(c, keep, counter)
	for gk: String in order:
		var list: Array = groups[gk]
		if list.size() < 2:
			continue
		var ck := "%s|%d|%d" % [species_id, variant, int(counter[0])]
		counter[0] = int(counter[0]) + 1
		var mesh: ArrayMesh = _merged.get(ck, null)
		if mesh == null:
			mesh = _merge_list(list)
			_merged[ck] = mesh
		var first: MeshInstance3D = list[0]
		var merged := MeshInstance3D.new()
		merged.mesh = mesh
		merged.material_override = first.material_override
		merged.cast_shadow = first.cast_shadow
		n.add_child(merged)
		for mi2: MeshInstance3D in list:
			n.remove_child(mi2)
			mi2.free()


static func _merge_list(list: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for mi: MeshInstance3D in list:
		var xf := mi.transform
		var arr := Geo.arrays(mi.mesh, 0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var base := verts.size()
		verts.append_array(xf * v)
		var nn: Variant = arr[Mesh.ARRAY_NORMAL]
		if nn is PackedVector3Array and (nn as PackedVector3Array).size() == v.size():
			# normals: inverse transpose (correct on stretched shapes); the shader normalizes them
			var nv: PackedVector3Array = nn
			norms.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * nv)
		else:
			for k in v.size():
				norms.append(Vector3.UP)
		var uu: Variant = arr[Mesh.ARRAY_TEX_UV]
		if uu is PackedVector2Array and (uu as PackedVector2Array).size() == v.size():
			var uv: PackedVector2Array = uu
			uvs.append_array(uv)
		else:
			uvs.resize(uvs.size() + v.size())
		var ii: Variant = arr[Mesh.ARRAY_INDEX]
		if ii is PackedInt32Array and (ii as PackedInt32Array).size() > 0:
			var start := idx.size()
			var iv: PackedInt32Array = ii
			idx.append_array(iv)
			if base > 0:
				for q in range(start, idx.size()):
					idx[q] += base
		else:
			for k2 in v.size():
				idx.append(base + k2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Ferrum's giant fly: as big as the explorer, a heavy segmented abdomen, a glowing yellow spine
## of plates from head to tail, four big yellow eyes, four veined wings, six dangling legs
func _build_giant_fly(col: Color, acc: Color, s: float) -> void:
	var shell := WorldProps.std(col, 0.35, 0.55)
	var dark := WorldProps.std(col.darkened(0.55), 0.5, 0.3)
	var glow_m := WorldProps.std(Color("#ffd23a"), 0.3, 0.0, Color("#ffcf20"), 3.2)
	# thorax and abdomen (segments, slightly drooping)
	WorldProps.part(bob, WorldProps.sphere(1.0, 16, 10), shell, Vector3(0, 0, s * 0.1), Vector3.ZERO, Vector3(s * 0.26, s * 0.24, s * 0.3))
	for i in 5:
		var k := float(i) / 4.0
		var r := lerpf(0.28, 0.12, k) * s
		WorldProps.part(bob, WorldProps.sphere(1.0, 14, 8), shell if i % 2 == 0 else dark, Vector3(0, -k * s * 0.12, -s * 0.2 - k * s * 0.55), Vector3(0.15 * k, 0, 0), Vector3(r, r * 0.92, r * 0.9))
	# the glowing spine: plates along the back
	for i in 8:
		var k2 := float(i) / 7.0
		var y := lerpf(s * 0.24, s * 0.1, k2) - k2 * k2 * s * 0.08
		var z := lerpf(s * 0.3, -s * 0.72, k2)
		WorldProps.part(bob, WorldProps.box(Vector3(s * 0.05, s * 0.09 * (1.0 - k2 * 0.5), s * 0.07)), glow_m, Vector3(0, y, z), Vector3(-0.3, 0, 0))
	# head with four big yellow eyes (two over two)
	head = Node3D.new()
	head.position = Vector3(0, s * 0.03, s * 0.42)
	bob.add_child(head)
	WorldProps.part(head, WorldProps.sphere(1.0, 14, 8), dark, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.17, s * 0.15, s * 0.15))
	var eye_m := WorldProps.std(Color("#ffe14a"), 0.15, 0.0, Color("#ffd400"), 2.4)
	for ey: float in [-1.0, 1.0]:
		for ex: float in [-1.0, 1.0]:
			WorldProps.part(head, WorldProps.sphere(s * 0.065, 12, 8), eye_m, Vector3(ex * s * 0.09, s * 0.03 + ey * s * 0.065, s * 0.1))
	WorldProps.part(head, WorldProps.cyl(s * 0.015, s * 0.03, s * 0.14, 6), dark, Vector3(0, -s * 0.09, s * 0.1), Vector3(0.9, 0, 0))
	# four wings (two pairs), see-through with dark veins
	var wing_m := WorldProps.std(Color(0.85, 0.9, 0.8, 0.35), 0.15, 0.0, Color(0.4, 0.35, 0.1), 0.3, 0.35)
	for pair in 2:
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * s * 0.12, s * 0.2, s * (0.12 - pair * 0.16))
			bob.add_child(pv)
			WorldProps.part(pv, WorldProps.sphere(1.0, 12, 4), wing_m, Vector3(sx * s * 0.45, 0, -s * 0.12), Vector3(0, sx * (0.25 + pair * 0.25), 0), Vector3(s * 0.48, s * 0.012, s * 0.17))
			WorldProps.part(pv, WorldProps.cyl(s * 0.006, s * 0.006, s * 0.85, 4), dark, Vector3(sx * s * 0.42, s * 0.01, -s * 0.12), Vector3(0, sx * (0.25 + pair * 0.25), PI / 2))
			wings.append([pv, sx])
	# six thin legs hanging below
	for i in 3:
		for sx: float in [-1.0, 1.0]:
			var lp := Node3D.new()
			lp.position = Vector3(sx * s * 0.12, -s * 0.15, s * (0.2 - i * 0.14))
			bob.add_child(lp)
			WorldProps.part(lp, WorldProps.cyl(s * 0.012, s * 0.018, s * 0.32, 5), dark, Vector3(sx * s * 0.05, -s * 0.15, 0), Vector3(0.3, 0, sx * 0.35))
			legs.append([lp, i * 1.3 + (0.0 if sx < 0.0 else 0.6)])


## Glacia's woolly giant: a huge shaggy walker made of hanging clumps of fur, four pillar legs,
## a drooping snout, curved ice tusks, small glowing eyes deep in the fur
func _build_woolly_giant(col: Color, acc: Color, s: float) -> void:
	var fur := skin(col)
	var fur_d := skin(col.darkened(0.2))
	var leg_len := s * 0.45
	var by := leg_len + s * 0.35
	# the body: a big core with many fur clumps hanging from it
	WorldProps.part(bob, WorldProps.sphere(1.0, 18, 12), fur, Vector3(0, by, 0), Vector3.ZERO, Vector3(s * 0.5, s * 0.45, s * 0.7))
	for i in 34:
		var a := rng.randf() * TAU
		var z := rng.randf_range(-0.6, 0.6) * s
		var y := by + rng.randf_range(-0.2, 0.35) * s
		var r := rng.randf_range(0.13, 0.22) * s
		var p := Vector3(cos(a) * s * 0.45, y - by + sin(a) * s * 0.25, z)
		if p.y < -s * 0.1:
			p.y = -s * 0.1
		WorldProps.part(bob, WorldProps.sphere(1.0, 10, 6), fur if i % 3 else fur_d, Vector3(p.x, by + p.y, p.z), Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)), Vector3(r, r * 1.6, r))
	# a fringe hanging low
	for i in 18:
		var a2 := TAU * i / 18.0
		var fp := Vector3(cos(a2) * s * 0.48, by - s * 0.32, sin(a2) * s * 0.66)
		WorldProps.part(bob, WorldProps.sphere(1.0, 8, 6), fur_d, fp, Vector3.ZERO, Vector3(s * 0.09, s * 0.2, s * 0.09))
	# four pillar legs
	var leg_m := skin(col.darkened(0.35))
	for i in 2:
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * s * 0.3, by - s * 0.2, (s * 0.38 if i == 0 else -s * 0.38))
			bob.add_child(pv)
			WorldProps.part(pv, WorldProps.cyl(s * 0.12, s * 0.15, leg_len + s * 0.2, 10), leg_m, Vector3(0, -(leg_len + s * 0.2) * 0.5, 0))
			WorldProps.part(pv, WorldProps.cyl(s * 0.16, s * 0.17, s * 0.06, 10), WorldProps.std(Color("#3a3a44"), 0.7), Vector3(0, -(leg_len + s * 0.22), 0))
			legs.append([pv, i * PI + (0.0 if sx < 0.0 else PI)])
	# head: shaggy, snout, tusks, eyes
	head = Node3D.new()
	head.position = Vector3(0, by + s * 0.12, s * 0.72)
	bob.add_child(head)
	WorldProps.part(head, WorldProps.sphere(1.0, 14, 8), fur, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.3, s * 0.28, s * 0.26))
	WorldProps.part(head, WorldProps.cyl(s * 0.04, s * 0.09, s * 0.5, 8), fur_d, Vector3(0, -s * 0.22, s * 0.18), Vector3(0.35, 0, 0))
	var ice := WorldProps.std(Color("#cfefff"), 0.08, 0.0, Color("#7fd0ff"), 0.6, 0.85)
	for sx: float in [-1.0, 1.0]:
		var pts: Array = CMesh.curve(Vector3(sx * s * 0.12, -s * 0.1, s * 0.12), Vector3(sx * s * 0.2, s * 0.08, s * 0.55), Vector3(sx * s * 0.05, -s * 0.2, 0.0), 6)
		var tusk := MeshInstance3D.new()
		tusk.mesh = CMesh.tube(pts, CMesh.taper(6, s * 0.035, s * 0.008), 7)
		tusk.material_override = ice
		head.add_child(tusk)
	_eyes(head, Vector3(0, s * 0.08, s * 0.2), s * 0.11, s * 0.035, true, Color("#7fd8ff"))


# ================================================================== strange savanna and sea animals
## A tapered limb from a to b (radius ra at a, rb at b)
func _seg(parent: Node3D, mat: Material, a: Vector3, b: Vector3, ra: float, rb: float, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = WorldProps.cyl(snappedf(rb / maxf(ra, 0.0001), 0.05), 1.0, 1.0, sides)
	mi.material_override = mat
	var dir := b - a
	var l := dir.length()
	var y := dir / maxf(l, 0.0001)
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	mi.transform = Transform3D(Basis(x * ra, y * l, z * ra), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


## An ellipsoid (unit sphere scaled)
func _ell(parent: Node3D, mat: Material, pos: Vector3, scl: Vector3, rot := Vector3.ZERO, seg := 14) -> MeshInstance3D:
	return WorldProps.part(parent, WorldProps.sphere(1.0, seg, maxi(4, seg / 2)), mat, pos, rot, scl)


## A smooth bent tube (necks, trunks, tusks, tails)
func _tube(parent: Node3D, mat: Material, a: Vector3, b: Vector3, bend: Vector3, r0: float, r1: float, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = CMesh.tube(CMesh.curve(a, b, bend, 7), CMesh.taper(7, r0, r1), sides)
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## One eye: white ball, dark pupil, a highlight (or a glowing eye)
func _eye1(parent: Node3D, pos: Vector3, r: float, glow := Color.TRANSPARENT) -> void:
	if glow.a > 0.0:
		_ell(parent, WorldProps.std(glow, 0.2, 0.0, glow, 2.4), pos, Vector3.ONE * r, Vector3.ZERO, 10)
		return
	_ell(parent, _mat(Color("#f4f1e8")), pos, Vector3.ONE * r, Vector3.ZERO, 10)
	_ell(parent, _mat(Color("#141018")), pos + Vector3(0, 0, r * 0.7), Vector3(r * 0.55, r * 0.6, r * 0.4), Vector3.ZERO, 8)
	_ell(parent, _mat(Color.WHITE, true, 1.0), pos + Vector3(r * 0.25, r * 0.3, r * 0.85), Vector3.ONE * r * 0.18, Vector3.ZERO, 6)


## Verdis savanna: a giraffe with TWO necks that fork at the shoulders. One head has a single
## huge eye, the other three small ones; glowing bulbs instead of horns, glowing patches
func _build_twin_giraffe(col: Color, acc: Color, s: float) -> void:
	var hd_m := _mat(col)
	var dark := _mat(col.darkened(0.45))
	var spot := WorldProps.std(acc.darkened(0.25), 0.8, 0.0, acc, 0.35)
	var leg_len := s * 0.95
	var by := leg_len + s * 0.16
	# body, a little higher at the front
	_ell(bob, hd_m, Vector3(0, by, 0), Vector3(s * 0.21, s * 0.19, s * 0.4), Vector3(-0.18, 0, 0))
	for i in 16:
		var a := rng.randf_range(-1.2, 1.2)
		var z := rng.randf_range(-0.85, 0.85)
		var p := Vector3(sin(a) * s * 0.2, by + cos(a) * s * 0.18 + z * s * 0.06, z * s * 0.38)
		_ell(bob, spot, p, Vector3(s * 0.055, s * 0.012, s * 0.06) * rng.randf_range(0.7, 1.3), Vector3(0, 0, -a), 8)
	# four stilt legs with knobbly knees and dark hooves
	for i in 2:
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * s * 0.11, by - s * 0.08, s * 0.28 if i == 0 else -s * 0.28)
			bob.add_child(pv)
			var knee := Vector3(0, -leg_len * 0.5, s * 0.02)
			_seg(pv, hd_m, Vector3.ZERO, knee, s * 0.045, s * 0.03)
			_ell(pv, dark, knee, Vector3.ONE * s * 0.04, Vector3.ZERO, 8)
			_seg(pv, hd_m, knee, Vector3(0, -leg_len + s * 0.04, 0), s * 0.03, s * 0.025)
			_ell(pv, dark, Vector3(0, -leg_len + s * 0.03, s * 0.01), Vector3(s * 0.04, s * 0.03, s * 0.05), Vector3.ZERO, 8)
			legs.append([pv, i * PI + (0.0 if sx < 0.0 else PI)])
	# the two necks hang on one pivot at the shoulders (they graze and look around together),
	# every head also wobbles on its own (the two heads rarely agree)
	head = Node3D.new()
	head.position = Vector3(0, by + s * 0.1, s * 0.3)
	bob.add_child(head)
	for sx: float in [-1.0, 1.0]:
		var top := Vector3(sx * s * 0.3, s * 1.05, s * 0.32)
		_tube(head, hd_m, Vector3(sx * s * 0.04, 0, 0), top, Vector3(sx * s * 0.08, 0, -s * 0.12), s * 0.07, s * 0.035)
		for k in 4:
			var q := Vector3(sx * s * 0.04, 0, 0).lerp(top, 0.2 + k * 0.2)
			_ell(head, spot, q + Vector3(0, 0, s * 0.03), Vector3(s * 0.04, s * 0.05, s * 0.012), Vector3.ZERO, 8)
		var hp := Node3D.new()
		hp.position = top
		head.add_child(hp)
		_ell(hp, hd_m, Vector3(0, 0, s * 0.06), Vector3(s * 0.07, s * 0.065, s * 0.14))
		_ell(hp, _mat(col.lightened(0.3)), Vector3(0, -s * 0.02, s * 0.18), Vector3(s * 0.05, s * 0.045, s * 0.05), Vector3.ZERO, 10)
		var bulb := WorldProps.std(acc, 0.3, 0.0, acc, 2.2)
		for j in 3:
			var bx := (j - 1) * s * 0.035
			_seg(hp, dark, Vector3(bx, s * 0.05, 0), Vector3(bx * 1.6, s * 0.15, -s * 0.02), s * 0.012, s * 0.009, 5)
			_ell(hp, bulb, Vector3(bx * 1.6, s * 0.16, -s * 0.02), Vector3.ONE * s * 0.022, Vector3.ZERO, 8)
		if sx < 0.0:
			_eye1(hp, Vector3(0, s * 0.03, s * 0.12), s * 0.045)                # one huge eye
		else:
			for j2 in 3:
				_eye1(hp, Vector3((j2 - 1) * s * 0.035, s * 0.035 + (0.0 if j2 == 1 else -s * 0.01), s * 0.13), s * 0.018)
		ears.append(hp)
	tail = Node3D.new()
	tail.position = Vector3(0, by + s * 0.05, -s * 0.4)
	bob.add_child(tail)
	_seg(tail, hd_m, Vector3.ZERO, Vector3(0, -s * 0.35, -s * 0.06), s * 0.015, s * 0.01, 5)
	_ell(tail, dark, Vector3(0, -s * 0.38, -s * 0.07), Vector3(s * 0.03, s * 0.06, s * 0.03), Vector3.ZERO, 8)


## Verdis savanna: an elephant on six legs with three trunks, ears like huge see-through sails
## (veined, it fans itself with them) and a little garden growing on its back
func _build_sail_elephant(col: Color, acc: Color, s: float) -> void:
	var hd_m := skin(col)
	var dark := skin(col.darkened(0.3))
	var leg_len := s * 0.5
	var by := leg_len + s * 0.36
	_ell(bob, hd_m, Vector3(0, by, 0), Vector3(s * 0.46, s * 0.4, s * 0.72), Vector3(0.05, 0, 0), 18)
	# wrinkles: darker bands
	for i in 5:
		_ell(bob, dark, Vector3(0, by - s * 0.02, (i - 2) * s * 0.26), Vector3(s * 0.47, s * 0.38, s * 0.03), Vector3.ZERO, 14)
	# six pillar legs with toenails
	var nail := _mat(Color("#efe6d2"))
	for i in 3:
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * s * 0.28, by - s * 0.22, lerpf(s * 0.45, -s * 0.45, i / 2.0))
			bob.add_child(pv)
			_seg(pv, hd_m, Vector3.ZERO, Vector3(0, -leg_len - s * 0.1, 0), s * 0.13, s * 0.11, 10)
			for nx in 3:
				_ell(pv, nail, Vector3((nx - 1) * s * 0.06, -leg_len - s * 0.08, s * 0.1), Vector3(s * 0.03, s * 0.03, s * 0.02), Vector3.ZERO, 6)
			legs.append([pv, i * 2.1 + (0.0 if sx < 0.0 else PI)])
	# the garden on its back: moss, flowers and a tiny flat-topped tree
	var top := Vector3(0, by + s * 0.36, -s * 0.05)
	_ell(bob, _mat(Color("#5f8a2a")), top, Vector3(s * 0.32, s * 0.08, s * 0.45), Vector3.ZERO, 12)
	_seg(bob, _mat(Color("#5a3a22")), top, top + Vector3(s * 0.05, s * 0.4, 0), s * 0.03, s * 0.018, 6)
	_ell(bob, _mat(Color("#6f9a2a")), top + Vector3(s * 0.05, s * 0.43, 0), Vector3(s * 0.26, s * 0.05, s * 0.22), Vector3.ZERO, 12)
	for i in 6:
		var fp := top + Vector3(rng.randf_range(-0.25, 0.25) * s, s * 0.06, rng.randf_range(-0.35, 0.35) * s)
		_ell(bob, WorldProps.std(acc, 0.5, 0.0, acc, 0.8), fp, Vector3.ONE * s * 0.03, Vector3.ZERO, 6)
	# head: domed forehead, three trunks, four short tusks, sail ears
	head = Node3D.new()
	head.position = Vector3(0, by + s * 0.12, s * 0.72)
	bob.add_child(head)
	_ell(head, hd_m, Vector3(0, 0, 0), Vector3(s * 0.3, s * 0.3, s * 0.26), Vector3.ZERO, 16)
	_ell(head, hd_m, Vector3(0, s * 0.16, -s * 0.02), Vector3(s * 0.22, s * 0.16, s * 0.2), Vector3.ZERO, 12)
	_eye1(head, Vector3(-s * 0.17, s * 0.06, s * 0.18), s * 0.045)
	_eye1(head, Vector3(s * 0.17, s * 0.06, s * 0.18), s * 0.045)
	for k in 3:
		var tp := Node3D.new()
		tp.position = Vector3((k - 1) * s * 0.11, -s * 0.06, s * 0.22)
		head.add_child(tp)
		var l := s * (0.85 if k == 1 else 0.62)
		_tube(tp, hd_m, Vector3.ZERO, Vector3((k - 1) * s * 0.18, -l, s * 0.18), Vector3(0, 0, s * 0.18), s * 0.07, s * 0.03, 8)
		tendrils.append([tp, float(k) * 2.1])
	var ivory := _mat(Color("#f2ead8"))
	for sx: float in [-1.0, 1.0]:
		for j in 2:
			var b0 := Vector3(sx * s * (0.16 + j * 0.06), -s * 0.12, s * 0.16)
			_tube(head, ivory, b0, b0 + Vector3(sx * s * 0.08, s * 0.05, s * (0.28 - j * 0.1)), Vector3(0, -s * 0.08, 0), s * 0.03, s * 0.006, 6)
	var sail := WorldProps.std(Color(acc.r, acc.g, acc.b, 0.55), 0.4, 0.0, acc * 0.4, 0.4, 0.55)
	var vein := _mat(col.darkened(0.4))
	for sx: float in [-1.0, 1.0]:
		var ep := Node3D.new()
		ep.position = Vector3(sx * s * 0.26, s * 0.05, -s * 0.05)
		head.add_child(ep)
		_ell(ep, sail, Vector3(sx * s * 0.42, s * 0.05, -s * 0.12), Vector3(s * 0.45, s * 0.5, s * 0.02), Vector3(0, sx * 0.35, 0), 16)
		for v in 5:
			var va := lerpf(-0.9, 0.9, v / 4.0)
			_seg(ep, vein, Vector3.ZERO, Vector3(sx * s * 0.8 * cos(va), s * 0.45 * sin(va) + s * 0.05, -s * 0.3 * cos(va)), s * 0.012, s * 0.004, 4)
		ears.append(ep)
	tail = Node3D.new()
	tail.position = Vector3(0, by + s * 0.05, -s * 0.72)
	bob.add_child(tail)
	_seg(tail, hd_m, Vector3.ZERO, Vector3(0, -s * 0.45, -s * 0.08), s * 0.035, s * 0.02, 6)
	_ell(tail, _mat(Color("#6f9a2a")), Vector3(0, -s * 0.48, -s * 0.09), Vector3(s * 0.06, s * 0.08, s * 0.06), Vector3.ZERO, 8)


## Aquora: a cow of the beaches. Its patches are pink coral and shell, its horns are branching
## corals, it has fins for ears, a snorkel on its head and webbed feet. The "mer" kind swims:
## a cow in front, a big fish tail behind
func _build_sea_cow(col: Color, acc: Color, s: float, mer: bool) -> void:
	var hd_m := _mat(col)
	var patch := _mat(acc)
	var pink := _mat(Color("#f2a0b0"))
	var leg_len := s * 0.42
	var by := (leg_len + s * 0.3) if not mer else 0.0
	_ell(bob, hd_m, Vector3(0, by, 0), Vector3(s * 0.34, s * 0.3, s * 0.55), Vector3.ZERO, 16)
	for i in 7:
		var a := rng.randf_range(-1.4, 1.4)
		var z := rng.randf_range(-0.7, 0.7)
		_ell(bob, patch, Vector3(sin(a) * s * 0.31, by + cos(a) * s * 0.27, z * s * 0.5), Vector3(s * 0.14, s * 0.03, s * 0.16) * rng.randf_range(0.7, 1.2), Vector3(0, 0, -a), 10)
	if not mer:
		for i in 2:
			for sx: float in [-1.0, 1.0]:
				var pv := Node3D.new()
				pv.position = Vector3(sx * s * 0.2, by - s * 0.15, s * 0.35 if i == 0 else -s * 0.35)
				bob.add_child(pv)
				_seg(pv, hd_m, Vector3.ZERO, Vector3(0, -leg_len - s * 0.12, 0), s * 0.07, s * 0.055)
				_ell(pv, _mat(acc.darkened(0.2)), Vector3(0, -leg_len - s * 0.13, s * 0.05), Vector3(s * 0.09, s * 0.025, s * 0.12), Vector3.ZERO, 10)
				legs.append([pv, i * PI + (0.0 if sx < 0.0 else PI)])
		# little udder-free belly: a pale soft underside
		_ell(bob, pink, Vector3(0, by - s * 0.2, -s * 0.05), Vector3(s * 0.2, s * 0.1, s * 0.3), Vector3.ZERO, 10)
	else:
		# front flippers and a long fish tail in three parts
		for sx: float in [-1.0, 1.0]:
			var fp := Node3D.new()
			fp.position = Vector3(sx * s * 0.28, -s * 0.12, s * 0.25)
			bob.add_child(fp)
			_ell(fp, _mat(acc.darkened(0.2)), Vector3(sx * s * 0.15, -s * 0.05, 0), Vector3(s * 0.2, s * 0.03, s * 0.1), Vector3(0, 0, sx * 0.4), 10)
			wings.append([fp, sx])
		tail = Node3D.new()
		tail.position = Vector3(0, 0, -s * 0.45)
		bob.add_child(tail)
		_ell(tail, hd_m, Vector3(0, 0, -s * 0.25), Vector3(s * 0.22, s * 0.2, s * 0.35), Vector3.ZERO, 12)
		_ell(tail, hd_m, Vector3(0, 0, -s * 0.6), Vector3(s * 0.12, s * 0.12, s * 0.25), Vector3.ZERO, 10)
		var fin := WorldProps.std(acc, 0.3, 0.0, acc * 0.3, 0.5, 0.85)
		_ell(tail, fin, Vector3(s * 0.15, 0, -s * 0.85), Vector3(s * 0.2, s * 0.02, s * 0.12), Vector3(0, -0.6, 0), 10)
		_ell(tail, fin, Vector3(-s * 0.15, 0, -s * 0.85), Vector3(s * 0.2, s * 0.02, s * 0.12), Vector3(0, 0.6, 0), 10)
	head = Node3D.new()
	head.position = Vector3(0, by + s * 0.15, s * 0.58)
	bob.add_child(head)
	_ell(head, hd_m, Vector3.ZERO, Vector3(s * 0.18, s * 0.18, s * 0.22), Vector3.ZERO, 14)
	_ell(head, pink, Vector3(0, -s * 0.07, s * 0.18), Vector3(s * 0.14, s * 0.1, s * 0.09), Vector3.ZERO, 12)
	for sx: float in [-1.0, 1.0]:
		_ell(head, _mat(Color("#5a2a36")), Vector3(sx * s * 0.05, -s * 0.06, s * 0.26), Vector3.ONE * s * 0.02, Vector3.ZERO, 6)
		_eye1(head, Vector3(sx * s * 0.1, s * 0.07, s * 0.15), s * 0.05)
		# coral horns: a branch with glowing tips
		var hb := Vector3(sx * s * 0.11, s * 0.15, 0)
		var ht := hb + Vector3(sx * s * 0.12, s * 0.2, -s * 0.02)
		var coral := _mat(Color("#ff7a8a"))
		_seg(head, coral, hb, ht, s * 0.03, s * 0.015, 6)
		_seg(head, coral, hb.lerp(ht, 0.5), hb.lerp(ht, 0.5) + Vector3(sx * s * 0.1, s * 0.05, s * 0.03), s * 0.015, s * 0.008, 5)
		var tipm := WorldProps.std(Color("#ffd0e0"), 0.3, 0.0, Color("#ff9ad0"), 1.6)
		_ell(head, tipm, ht, Vector3.ONE * s * 0.02, Vector3.ZERO, 6)
		# fin ears
		var ep := Node3D.new()
		ep.position = Vector3(sx * s * 0.17, s * 0.04, -s * 0.04)
		head.add_child(ep)
		_ell(ep, WorldProps.std(acc, 0.3, 0.0, acc * 0.3, 0.5, 0.85), Vector3(sx * s * 0.08, 0, -s * 0.03), Vector3(s * 0.1, s * 0.015, s * 0.06), Vector3(0, 0, sx * 0.3), 10)
		ears.append(ep)
	# a snorkel curving back over the head
	_tube(head, _mat(Color("#ffd27a")), Vector3(0, s * 0.16, -s * 0.02), Vector3(0, s * 0.42, -s * 0.12), Vector3(0, s * 0.02, s * 0.06), s * 0.025, s * 0.03, 6)
	if not mer:
		tail = Node3D.new()
		tail.position = Vector3(0, by + s * 0.1, -s * 0.55)
		bob.add_child(tail)
		_seg(tail, hd_m, Vector3.ZERO, Vector3(0, -s * 0.3, -s * 0.05), s * 0.02, s * 0.015, 5)
		_ell(tail, WorldProps.std(acc, 0.3, 0.0, acc * 0.3, 0.5, 0.85), Vector3(0, -s * 0.34, -s * 0.06), Vector3(s * 0.08, s * 0.06, s * 0.012), Vector3.ZERO, 10)


## Aquora beaches: a rabbit with a spiral sea-snail shell on its back, three eyes and long
## see-through fin ears
func _build_shell_rabbit(col: Color, acc: Color, s: float) -> void:
	var fur := _mat(col)
	_ell(bob, fur, Vector3(0, s * 0.42, 0), Vector3(s * 0.4, s * 0.36, s * 0.46), Vector3.ZERO, 14)
	# the shell: a spiral of shrinking rings, striped
	var sh1 := _mat(acc)
	var sh2 := _mat(acc.darkened(0.35))
	for i in 5:
		var k := float(i) / 4.0
		var r := s * lerpf(0.34, 0.06, k)
		_ell(bob, sh1 if i % 2 == 0 else sh2, Vector3(0, s * (0.66 + k * 0.42), -s * (0.08 + k * 0.1)), Vector3(r, r * 0.55, r), Vector3(0.3, k * 2.0, 0), 14)
	_seg(bob, sh1, Vector3(0, s * 1.08, -s * 0.18), Vector3(0, s * 1.24, -s * 0.22), s * 0.04, 0.0, 6)
	head = Node3D.new()
	head.position = Vector3(0, s * 0.55, s * 0.36)
	bob.add_child(head)
	_ell(head, fur, Vector3.ZERO, Vector3(s * 0.24, s * 0.22, s * 0.24), Vector3.ZERO, 12)
	_ell(head, _mat(Color("#ff9ab0")), Vector3(0, -s * 0.03, s * 0.23), Vector3.ONE * s * 0.035, Vector3.ZERO, 6)
	_eye1(head, Vector3(-s * 0.1, s * 0.05, s * 0.17), s * 0.055)
	_eye1(head, Vector3(s * 0.1, s * 0.05, s * 0.17), s * 0.055)
	_eye1(head, Vector3(0, s * 0.16, s * 0.15), s * 0.04)
	var fin := WorldProps.std(Color(acc.r, acc.g, acc.b, 0.6), 0.3, 0.0, acc * 0.35, 0.5, 0.6)
	for sx: float in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(sx * s * 0.1, s * 0.75, s * 0.3)
		bob.add_child(e)
		_ell(e, fin, Vector3(sx * s * 0.04, s * 0.32, 0), Vector3(s * 0.08, s * 0.36, s * 0.025), Vector3(0, 0, -sx * 0.25), 12)
		_seg(e, _mat(col.darkened(0.2)), Vector3.ZERO, Vector3(sx * s * 0.08, s * 0.62, 0), s * 0.015, s * 0.008, 5)
		ears.append(e)
		_ell(bob, fur, Vector3(sx * s * 0.2, s * 0.08, s * 0.08), Vector3(s * 0.12, s * 0.08, s * 0.24), Vector3.ZERO, 8)


## Aquora: a small rabbit that lives inside a floating bubble and drifts over the water
func _build_bubble_bunny(col: Color, acc: Color, s: float) -> void:
	var fur := _mat(col)
	var bubble := WorldProps.std(Color(0.8, 0.95, 1.0, 0.22), 0.05, 0.0, acc * 0.25, 0.4, 0.22)
	_ell(bob, bubble, Vector3.ZERO, Vector3.ONE * s * 0.55, Vector3.ZERO, 18)
	_ell(bob, _mat(Color.WHITE, true, 1.4), Vector3(s * 0.22, s * 0.3, s * 0.3), Vector3(s * 0.08, s * 0.05, s * 0.02), Vector3(0, 0, 0.6), 8)
	_ell(bob, fur, Vector3(0, -s * 0.12, 0), Vector3(s * 0.22, s * 0.2, s * 0.26), Vector3.ZERO, 12)
	head = Node3D.new()
	head.position = Vector3(0, s * 0.02, s * 0.17)
	bob.add_child(head)
	_ell(head, fur, Vector3.ZERO, Vector3.ONE * s * 0.15, Vector3.ZERO, 12)
	_eye1(head, Vector3(-s * 0.06, s * 0.03, s * 0.12), s * 0.035)
	_eye1(head, Vector3(s * 0.06, s * 0.03, s * 0.12), s * 0.035)
	for sx: float in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(sx * s * 0.06, s * 0.1, 0)
		head.add_child(e)
		_ell(e, fur, Vector3(sx * s * 0.03, s * 0.14, -s * 0.04), Vector3(s * 0.045, s * 0.16, s * 0.03), Vector3(-0.5, 0, -sx * 0.3), 10)
		_ell(e, _mat(acc), Vector3(sx * s * 0.03, s * 0.14, -s * 0.03), Vector3(s * 0.025, s * 0.12, s * 0.02), Vector3(-0.5, 0, -sx * 0.3), 8)
		ears.append(e)


## Verdis tropics: strange frogs. frog_eyes = how many eyes (on stalks with "stalks"), frog_legs
## = leg length (stilt frogs stand tall), frog_sac = a glowing throat sac that pulses,
## frog_frill = a leaf-like frill on the back that it spreads like an umbrella
func _build_frog(col: Color, acc: Color, s: float) -> void:
	var skin_m := _mat(col)
	var belly := _mat(col.lightened(0.45))
	var spot := _mat(acc)
	var legs_k := float(sp.get("frog_legs", 1.0))
	var by := s * (0.22 + 0.25 * (legs_k - 1.0))
	# a squat, wide body, flat head joined to it
	_ell(bob, skin_m, Vector3(0, by + s * 0.18, -s * 0.05), Vector3(s * 0.34, s * 0.2, s * 0.38), Vector3(-0.25, 0, 0))
	_ell(bob, belly, Vector3(0, by + s * 0.1, 0), Vector3(s * 0.3, s * 0.14, s * 0.32), Vector3(-0.25, 0, 0))
	for i in 7:
		_ell(bob, spot, Vector3(rng.randf_range(-0.2, 0.2) * s, by + s * 0.33, rng.randf_range(-0.3, 0.2) * s), Vector3(s * 0.05, s * 0.02, s * 0.05), Vector3.ZERO, 8)
	head = Node3D.new()
	head.position = Vector3(0, by + s * 0.24, s * 0.25)
	bob.add_child(head)
	_ell(head, skin_m, Vector3.ZERO, Vector3(s * 0.3, s * 0.14, s * 0.22), Vector3.ZERO, 14)
	# a wide mouth line
	_ell(head, _mat(col.darkened(0.5)), Vector3(0, -s * 0.03, s * 0.12), Vector3(s * 0.26, s * 0.012, s * 0.1), Vector3.ZERO, 10)
	var n_eyes := int(sp.get("frog_eyes", 2))
	var stalks := bool(sp.get("frog_stalks", false))
	for i in n_eyes:
		var x := (float(i) / maxf(n_eyes - 1, 1) - 0.5) * s * 0.36 if n_eyes > 1 else 0.0
		var y := s * (0.1 + (0.04 if i % 2 == 1 and n_eyes > 2 else 0.0))
		var ep := Vector3(x, y, s * 0.06)
		if stalks:
			var top := ep + Vector3(x * 0.4, s * 0.22, 0)
			_seg(head, skin_m, ep, top, s * 0.025, s * 0.02, 5)
			ep = top
		_eye1(head, ep, s * 0.065, Color(sp.get("eye_glow", Color.TRANSPARENT)))
	# throat sac that pulses (glows at night)
	if bool(sp.get("frog_sac", false)):
		var sac := WorldProps.part(head, WorldProps.sphere(1.0, 12, 8), WorldProps.std(acc, 0.3, 0.0, acc, 1.6), Vector3(0, -s * 0.09, s * 0.08), Vector3.ZERO, Vector3.ONE * s * 0.11)
		organs.append([sac, s * 0.11, 0.0])
	# a leaf-like frill on the back
	if bool(sp.get("frog_frill", false)):
		var fr_m := WorldProps.std(acc, 0.5, 0.0, acc * 0.3, 0.5, 0.85)
		for sx: float in [-1.0, 1.0]:
			var fp := Node3D.new()
			fp.position = Vector3(sx * s * 0.08, by + s * 0.34, -s * 0.05)
			bob.add_child(fp)
			_ell(fp, fr_m, Vector3(sx * s * 0.2, s * 0.06, 0), Vector3(s * 0.24, s * 0.015, s * 0.2), Vector3(0, 0, sx * 0.5), 12)
			for v in 3:
				_seg(fp, _mat(acc.darkened(0.35)), Vector3.ZERO, Vector3(sx * s * 0.4, s * 0.14, (v - 1) * s * 0.15), s * 0.008, s * 0.004, 4)
			ears.append(fp)
	# legs: folded back legs (long on stilt frogs), short front legs, toe pads
	var leg_m := _mat(col.darkened(0.15))
	var pad := _mat(acc.lightened(0.2))
	for sx: float in [-1.0, 1.0]:
		var hip := Vector3(sx * s * 0.22, by + s * 0.12, -s * 0.22)
		var knee := hip + Vector3(sx * s * 0.2, s * 0.12 * legs_k, s * 0.1)
		var foot := Vector3(sx * s * 0.28, 0.0, -s * 0.05)
		_seg(bob, leg_m, hip, knee, s * 0.07, s * 0.05, 6)
		_seg(bob, leg_m, knee, foot, s * 0.05, s * 0.03, 6)
		_ell(bob, pad, foot + Vector3(0, s * 0.01, s * 0.06), Vector3(s * 0.08, s * 0.015, s * 0.1), Vector3.ZERO, 8)
		var arm := Vector3(sx * s * 0.2, by + s * 0.1, s * 0.15)
		_seg(bob, leg_m, arm, Vector3(sx * s * 0.24, 0.0, s * 0.24), s * 0.04, s * 0.025, 5)
		_ell(bob, pad, Vector3(sx * s * 0.24, s * 0.01, s * 0.28), Vector3.ONE * s * 0.035, Vector3.ZERO, 6)


## Verdis rainforest: a baboon on all fours - high shoulders, a shaggy mane, a long dog-like
## muzzle with a red nose and glowing blue ridged cheeks, two tails curled like question marks
func _build_baboon(col: Color, acc: Color, s: float) -> void:
	var fur := skin(col)
	var dark := skin(col.darkened(0.35))
	var mane := skin(col.lightened(0.15))
	var leg_f := s * 0.5
	var leg_b := s * 0.4
	var by := s * 0.5
	# body slopes down from the shoulders to the hips
	_ell(bob, fur, Vector3(0, by, 0), Vector3(s * 0.2, s * 0.18, s * 0.36), Vector3(0.22, 0, 0), 14)
	for i in 10:
		var a := rng.randf_range(-1.6, 1.6)
		_ell(bob, mane, Vector3(sin(a) * s * 0.16, by + s * 0.1 + cos(a) * s * 0.08, s * rng.randf_range(0.12, 0.3)), Vector3(s * 0.09, s * 0.13, s * 0.08), Vector3(rng.randf_range(-0.4, 0.4), 0, a * 0.4), 8)
	# legs (front longer)
	for i in 2:
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			var front := i == 0
			pv.position = Vector3(sx * s * 0.13, by + (s * 0.04 if front else -s * 0.04), s * 0.26 if front else -s * 0.26)
			bob.add_child(pv)
			var ll := (leg_f if front else leg_b) + (s * 0.04 if front else -s * 0.04)
			var knee := Vector3(0, -ll * 0.5, (-s * 0.04 if front else s * 0.06))
			_seg(pv, fur, Vector3.ZERO, knee, s * 0.06, s * 0.045, 6)
			_seg(pv, fur, knee, Vector3(0, -by - (s * 0.04 if front else -s * 0.04) + s * 0.02, 0), s * 0.045, s * 0.035, 6)
			_ell(pv, dark, Vector3(0, -by - (s * 0.04 if front else -s * 0.04) + s * 0.02, s * 0.04), Vector3(s * 0.05, s * 0.025, s * 0.08), Vector3.ZERO, 8)
			legs.append([pv, i * PI + (0.0 if sx < 0.0 else PI)])
	# head with a long muzzle
	head = Node3D.new()
	head.position = Vector3(0, by + s * 0.12, s * 0.38)
	bob.add_child(head)
	_ell(head, fur, Vector3.ZERO, Vector3(s * 0.12, s * 0.12, s * 0.12), Vector3.ZERO, 12)
	_ell(head, dark, Vector3(0, -s * 0.04, s * 0.15), Vector3(s * 0.065, s * 0.07, s * 0.14), Vector3(0.2, 0, 0), 10)
	_ell(head, _mat(Color("#e8282a")), Vector3(0, -s * 0.02, s * 0.27), Vector3(s * 0.04, s * 0.035, s * 0.03), Vector3.ZERO, 8)
	var ridge := WorldProps.std(acc, 0.3, 0.0, acc, 1.8)
	for sx: float in [-1.0, 1.0]:
		for k in 3:
			_ell(head, ridge, Vector3(sx * s * (0.05 + k * 0.006), s * (0.0 - k * 0.025), s * 0.14), Vector3(s * 0.012, s * 0.018, s * 0.09), Vector3(0.2, 0, 0), 6)
		_eye1(head, Vector3(sx * s * 0.055, s * 0.05, s * 0.09), s * 0.03)
		_ell(head, dark, Vector3(sx * s * 0.11, s * 0.06, -s * 0.02), Vector3(s * 0.03, s * 0.04, s * 0.02), Vector3.ZERO, 6)
	# two tails, curled
	tail = Node3D.new()
	tail.position = Vector3(0, by + s * 0.02, -s * 0.34)
	bob.add_child(tail)
	for sx: float in [-1.0, 1.0]:
		_tube(tail, fur, Vector3(sx * s * 0.03, 0, 0), Vector3(sx * s * 0.12, s * 0.32, -s * 0.18), Vector3(sx * s * 0.05, s * 0.2, -s * 0.15), s * 0.025, s * 0.012, 6)
		_ell(tail, mane, Vector3(sx * s * 0.12, s * 0.33, -s * 0.18), Vector3.ONE * s * 0.035, Vector3.ZERO, 6)


## Rainforest bird: a toucan (huge striped beak) or, with "short_beak", a parrot (hooked beak,
## long tail). It flies in circles between the trees.
func _build_toucan(col: Color, acc: Color, s: float) -> void:
	var body_m := skin(col)
	var white := skin(Color(1.0, 0.97, 0.82))
	var beak_m := _mat(acc)
	var short_beak := bool(sp.get("short_beak", false))
	var wing_c: Color = sp.get("wing_color", col)
	var wing_m := skin(wing_c)
	_ell(bob, body_m, Vector3.ZERO, Vector3(s * 0.14, s * 0.13, s * 0.3), Vector3(-0.2, 0, 0), 12)
	_ell(bob, white if not short_beak else skin(acc.lightened(0.2)), Vector3(0, -s * 0.03, s * 0.17), Vector3(s * 0.11, s * 0.11, s * 0.1), Vector3.ZERO, 10)
	_ell(bob, _mat(Color("#e8282a")), Vector3(0, -s * 0.07, -s * 0.27), Vector3(s * 0.08, s * 0.04, s * 0.08), Vector3.ZERO, 8)
	head = Node3D.new()
	head.position = Vector3(0, s * 0.1, s * 0.3)
	bob.add_child(head)
	_ell(head, body_m, Vector3.ZERO, Vector3(s * 0.1, s * 0.1, s * 0.11), Vector3.ZERO, 12)
	if short_beak:
		_ell(head, _mat(Color("#f2ead8")), Vector3(0, -s * 0.04, s * 0.11), Vector3(s * 0.05, s * 0.065, s * 0.07), Vector3(0.5, 0, 0), 8)
	else:
		_seg(head, beak_m, Vector3(0, -s * 0.005, s * 0.05), Vector3(0, -s * 0.07, s * 0.5), s * 0.07, s * 0.025, 8)
		_seg(head, _mat(Color("#c8201a")), Vector3(0, s * 0.02, s * 0.06), Vector3(0, -s * 0.02, s * 0.34), s * 0.025, s * 0.015, 6)
		_ell(head, _mat(Color("#1a1218")), Vector3(0, -s * 0.075, s * 0.5), Vector3(s * 0.03, s * 0.03, s * 0.04), Vector3.ZERO, 6)
	for sx: float in [-1.0, 1.0]:
		_ell(head, _mat(Color("#3fc8ff")), Vector3(sx * s * 0.075, s * 0.025, s * 0.06), Vector3(s * 0.04, s * 0.04, s * 0.02), Vector3.ZERO, 8)
		_eye1(head, Vector3(sx * s * 0.085, s * 0.025, s * 0.075), s * 0.02)
	# tail
	var tl := 0.62 if short_beak else 0.45
	_seg(bob, body_m if not short_beak else wing_m, Vector3(0, 0, -s * 0.26), Vector3(0, -s * 0.06, -s * tl), s * 0.07, s * 0.045, 6)
	# wings (flap while flying)
	for sx: float in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.11, s * 0.05, s * 0.06)
		bob.add_child(pv)
		_ell(pv, wing_m, Vector3(sx * s * 0.3, 0, -s * 0.08), Vector3(s * 0.34, s * 0.015, s * 0.14), Vector3(0, sx * 0.2, 0), 10)
		wings.append([pv, sx])
	# feet
	for sx: float in [-1.0, 1.0]:
		_seg(bob, _mat(Color("#8a8a90")), Vector3(sx * s * 0.05, -s * 0.1, s * 0.02), Vector3(sx * s * 0.05, -s * 0.2, s * 0.04), s * 0.012, s * 0.01, 4)


## Capybara poses: lying down (legs folded under, belly on the ground), sitting up on its
## haunches, swimming (body low in the water, head up, legs paddling), twitching ears
func _animate_capybara(delta: float) -> void:
	var still := clampf(1.0 - moving * 2.0, 0.0, 1.0)
	lie_k = move_toward(lie_k, still if idle_mode == "rest" and swim_k < 0.3 else 0.0, delta * 0.8)
	var want_sit := still if idle_mode == "look" and swim_k < 0.3 and (int(t * 0.13 + float(variant)) % 3 == 0) else 0.0
	sit_k = move_toward(sit_k, want_sit, delta * 0.9)
	var s := size
	bob.position.y -= lie_k * s * 0.17 + sit_k * s * 0.05
	bob.rotation.x = -sit_k * 0.32 + swim_k * -0.06
	for l: Array in legs:
		var pv: Node3D = l[0]
		var front := pv.position.z > 0.0
		if lie_k > 0.0:
			pv.rotation.x = lerpf(pv.rotation.x, (-1.35 if front else 1.25), lie_k)
		if sit_k > 0.0 and not front:
			pv.rotation.x = lerpf(pv.rotation.x, 1.1, sit_k)
		if swim_k > 0.0:
			pv.rotation.x = lerpf(pv.rotation.x, sin(t * 5.0 + float(l[1])) * 0.7, swim_k)
	for e: Node3D in ears:
		var tw := maxf(0.0, sin(t * 0.7 + e.position.x * 40.0) * 8.0 - 7.0)
		e.rotation.z = signf(e.position.x) * tw * 0.5


## Marsh goose: a big, heavy goose (it carries you across lakes and the sea shallows): a plump
## boat-shaped body, a long S-curved neck, a black head and neck with a white cheek patch, a
## dark orange-brown bill, folded grey-brown wings with pale edges, a short dark tail, orange
## legs with webbed feet. Feet at y = 0 like the other walkers.
func _build_goose(col: Color, acc: Color, s: float) -> void:
	var body_c := Color.from_hsv(col.h, col.s * rng.randf_range(0.8, 1.1), col.v * rng.randf_range(0.9, 1.08))
	var body_m := _fur_mat(body_c)
	var belly_m := _fur_mat(body_c.lightened(0.45))
	var wing_m := _fur_mat(body_c.darkened(0.18))
	var black := _plain_mat("goose_black", Color("#1c1b1a"), 0.7)
	var white := _plain_mat("goose_white", Color("#e8e4da"), 0.75)
	var bill := _plain_mat("goose_bill_%s" % acc.to_html(false), acc, 0.45)
	var leg_m := _plain_mat("goose_leg", Color("#c8743a"), 0.6)
	var hy := s * 0.26
	# ---- body: plump, boat-shaped, the chest a little higher
	_ell(bob, body_m, Vector3(0, hy + s * 0.1, -s * 0.02), Vector3(s * 0.16, s * 0.14, s * 0.3), Vector3(0.08, 0, 0), 18)
	_ell(bob, belly_m, Vector3(0, hy + s * 0.05, -s * 0.03), Vector3(s * 0.145, s * 0.11, s * 0.26), Vector3(0.08, 0, 0), 16)
	_ell(bob, body_m, Vector3(0, hy + s * 0.13, s * 0.17), Vector3(s * 0.12, s * 0.12, s * 0.13), Vector3(-0.2, 0, 0), 14)
	# folded wings along the sides, pale feather edges
	for sx: float in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.12, hy + s * 0.15, s * 0.05)
		bob.add_child(pv)
		_ell(pv, wing_m, Vector3(sx * s * 0.02, 0, -s * 0.12), Vector3(s * 0.05, s * 0.09, s * 0.24), Vector3(0.12, sx * 0.08, 0), 12)
		for f in 3:
			_ell(pv, belly_m, Vector3(sx * s * 0.035, -s * (0.03 + f * 0.025), -s * (0.06 + f * 0.07)), Vector3(s * 0.02, s * 0.012, s * 0.07), Vector3(0.15, 0, 0), 8)
		wings.append([pv, sx])
	# short dark tail, tipped up
	_ell(bob, black, Vector3(0, hy + s * 0.16, -s * 0.31), Vector3(s * 0.08, s * 0.035, s * 0.08), Vector3(0.45, 0, 0), 10)
	_ell(bob, white, Vector3(0, hy + s * 0.08, -s * 0.28), Vector3(s * 0.07, s * 0.04, s * 0.05), Vector3(0.2, 0, 0), 8)
	# ---- the long S-curved black neck
	var base := Vector3(0, hy + s * 0.2, s * 0.24)
	var mid := Vector3(0, hy + s * 0.38, s * 0.3)
	var top := Vector3(0, hy + s * 0.52, s * 0.27)
	_seg(bob, black, base, mid, s * 0.06, s * 0.042, 10)
	_seg(bob, black, mid, top, s * 0.042, s * 0.038, 10)
	head = Node3D.new()
	head.position = top + Vector3(0, s * 0.03, s * 0.01)
	bob.add_child(head)
	_ell(head, black, Vector3.ZERO, Vector3(s * 0.05, s * 0.05, s * 0.07), Vector3.ZERO, 12)
	# the white cheek patch ("chin strap")
	for sx: float in [-1.0, 1.0]:
		_ell(head, white, Vector3(sx * s * 0.032, -s * 0.015, -s * 0.005), Vector3(s * 0.022, s * 0.032, s * 0.04), Vector3(0, 0, 0), 8)
	_seg(head, bill, Vector3(0, -s * 0.005, s * 0.05), Vector3(0, -s * 0.018, s * 0.13), s * 0.024, s * 0.012, 8)
	var eye_m := _plain_mat("goose_eye", Color("#100c08"), 0.08)
	for sx: float in [-1.0, 1.0]:
		_ell(head, eye_m, Vector3(sx * s * 0.043, s * 0.015, s * 0.025), Vector3(s * 0.008, s * 0.009, s * 0.009), Vector3.ZERO, 6)
	# ---- legs: orange, the knee hidden in the body, webbed feet
	for sx: float in [-1.0, 1.0]:
		var lp := Node3D.new()
		lp.position = Vector3(sx * s * 0.06, hy, -s * 0.02)
		bob.add_child(lp)
		var foot := Vector3(0, -hy + s * 0.012, s * 0.02)
		_seg(lp, leg_m, Vector3.ZERO, foot, s * 0.018, s * 0.014, 6)
		_ell(lp, leg_m, foot + Vector3(0, 0, s * 0.04), Vector3(s * 0.04, s * 0.008, s * 0.05), Vector3.ZERO, 8)
		legs.append([lp, 0.0 if sx < 0.0 else PI])


## Panama capybara (Hydrochoerus isthmius): a low, heavy barrel of a body with the rump a
## little higher than the shoulders and no tail, short thick legs, a big deep head with a blunt
## rounded muzzle, eyes and ears set high (it can look out while lying in the water almost
## hidden). Built as ONE smooth, uniform shape in one fur colour (no separate patches, toes or
## glands sticking out). Every animal gets one of four colourings and its own size.
func _build_capybara(col: Color, _acc: Color, s: float) -> void:
	var hue_shift := rng.randf_range(-0.025, 0.02)
	var base := Color.from_hsv(fposmod(col.h + hue_shift, 1.0), clampf(col.s * rng.randf_range(0.85, 1.15), 0.0, 1.0), col.v * rng.randf_range(0.85, 1.1))
	# ONE fur for the whole animal: a uniform, smooth body (no patches or parts sticking out)
	var fur := _fur_mat(base)
	var dark := _plain_mat("capy_skin", Color("#2e2622"), 0.55)
	# ---- body: one smooth barrel, the rump a little higher and rounder than the shoulders;
	# the parts overlap deeply so they melt into one shape
	_ell(bob, fur, Vector3(0, s * 0.31, -s * 0.03), Vector3(s * 0.18, s * 0.18, s * 0.36), Vector3(0.04, 0, 0), 18)
	_ell(bob, fur, Vector3(0, s * 0.325, -s * 0.18), Vector3(s * 0.175, s * 0.185, s * 0.2), Vector3.ZERO, 18)
	_ell(bob, fur, Vector3(0, s * 0.30, s * 0.2), Vector3(s * 0.15, s * 0.16, s * 0.18), Vector3(-0.1, 0, 0), 16)
	# ---- neck: short and thick, flowing into the head
	_ell(bob, fur, Vector3(0, s * 0.35, s * 0.31), Vector3(s * 0.12, s * 0.125, s * 0.12), Vector3(-0.45, 0, 0), 14)
	# ---- legs: short, thick, rounded at the bottom (no toes sticking out)
	for i in 2:
		for sx: float in [-1.0, 1.0]:
			var front := i == 0
			var pv := Node3D.new()
			var hy := s * (0.2 if front else 0.215)
			pv.position = Vector3(sx * s * (0.095 if front else 0.105), hy, s * (0.21 if front else -0.24))
			bob.add_child(pv)
			var foot := Vector3(0, -hy + s * 0.03, s * 0.01)
			_seg(pv, fur, Vector3.ZERO, foot, s * 0.06, s * 0.045, 10)
			_ell(pv, fur, foot, Vector3(s * 0.047, s * 0.03, s * 0.055), Vector3.ZERO, 10)
			legs.append([pv, i * PI + (0.0 if sx < 0.0 else PI)])
	# ---- head: big, deep, flat on top, a blunt rounded muzzle - all in the same fur
	head = Node3D.new()
	head.position = Vector3(0, s * 0.43, s * 0.4)
	head.scale = Vector3.ONE * 1.15
	bob.add_child(head)
	_ell(head, fur, Vector3(0, 0, -s * 0.01), Vector3(s * 0.1, s * 0.1, s * 0.12), Vector3.ZERO, 16)
	_ell(head, fur, Vector3(0, -s * 0.01, s * 0.1), Vector3(s * 0.088, s * 0.095, s * 0.11), Vector3.ZERO, 16)
	_ell(head, fur, Vector3(0, -s * 0.015, s * 0.16), Vector3(s * 0.08, s * 0.085, s * 0.05), Vector3.ZERO, 14)
	# a small dark nose, flush with the muzzle
	_ell(head, dark, Vector3(0, s * 0.018, s * 0.2), Vector3(s * 0.034, s * 0.016, s * 0.008), Vector3(-0.25, 0, 0), 10)
	# eyes high on the head: dark and glossy, set into the fur
	var eye_m := _plain_mat("capy_eye", Color("#1c120c"), 0.06)
	for sx: float in [-1.0, 1.0]:
		_ell(head, eye_m, Vector3(sx * s * 0.082, s * 0.045, s * 0.03), Vector3(s * 0.014, s * 0.017, s * 0.018), Vector3(0, sx * 0.3, 0), 10)
	# small round ears lying close to the head (they twitch)
	for sx: float in [-1.0, 1.0]:
		var ep := Node3D.new()
		ep.position = Vector3(sx * s * 0.066, s * 0.085, -s * 0.07)
		head.add_child(ep)
		_ell(ep, fur, Vector3.ZERO, Vector3(s * 0.022, s * 0.02, s * 0.012), Vector3(-0.2, sx * 0.4, sx * 0.3), 10)
		ears.append(ep)


static var _plain := {}
## A plain shared material (skin, wet eyes)
func _plain_mat(key: String, c: Color, rough: float) -> StandardMaterial3D:
	if _plain.has(key):
		return _plain[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic_specular = 0.9 if rough < 0.2 else 0.5
	_plain[key] = m
	return m


## Fur: strands running along the body (an anisotropic noise texture and its normal map,
## mapped from all sides), very rough, with a soft sheen at the edges like real hair.
## One material per colour (shared by all animals of that colouring).
static var _fur_tex: Array = []
static var _fur_cache := {}
func _fur_mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if _fur_cache.has(key):
		return _fur_cache[key]
	if _fur_tex.is_empty():
		var nz := FastNoiseLite.new()
		nz.seed = 7
		nz.noise_type = FastNoiseLite.TYPE_SIMPLEX
		nz.frequency = 0.9
		var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
		var hm := Image.create(128, 128, false, Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				# long thin strands: stretched along y, a second finer layer, tileable
				var a := TAU * x / 128.0
				var b2 := TAU * y / 128.0
				var n1 := nz.get_noise_3d(cos(a) * 6.0, sin(a) * 6.0, cos(b2) * 0.6 + sin(b2) * 0.6)
				var n2 := nz.get_noise_3d(cos(a) * 14.0 + 3.0, sin(a) * 14.0, cos(b2) * 1.4)
				var v := clampf(0.55 + n1 * 0.35 + n2 * 0.25, 0.0, 1.0)
				img.set_pixel(x, y, Color(v * 0.28 + 0.72, v * 0.28 + 0.72, v * 0.28 + 0.72))
				hm.set_pixel(x, y, Color(v, v, v))
		img.generate_mipmaps()
		hm.bump_map_to_normal_map(6.0)
		hm.generate_mipmaps()
		_fur_tex = [ImageTexture.create_from_image(img), ImageTexture.create_from_image(hm)]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.albedo_texture = _fur_tex[0]
	m.normal_enabled = true
	m.normal_texture = _fur_tex[1]
	m.normal_scale = 0.55
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 2.0
	m.uv1_scale = Vector3(70.0, 24.0, 70.0)
	m.roughness = 0.93
	m.rim_enabled = true
	m.rim = 0.12
	m.rim_tint = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fur_cache[key] = m
	return m


## Dolphin / whale: a smooth torpedo with a beak, dorsal fin, flippers and tail flukes
func _build_dolphin(col: Color, acc: Color, s: float) -> void:
	var back := skin(col)
	var belly := skin(col.lightened(0.55))
	_ell(bob, back, Vector3.ZERO, Vector3(s * 0.16, s * 0.15, s * 0.5), Vector3.ZERO, 14)
	_ell(bob, belly, Vector3(0, -s * 0.06, s * 0.04), Vector3(s * 0.135, s * 0.1, s * 0.45), Vector3.ZERO, 12)
	head = Node3D.new()
	head.position = Vector3(0, s * 0.02, s * 0.46)
	bob.add_child(head)
	_ell(head, back, Vector3.ZERO, Vector3(s * 0.13, s * 0.12, s * 0.16), Vector3.ZERO, 12)
	_seg(head, belly, Vector3(0, -s * 0.03, s * 0.1), Vector3(0, -s * 0.04, s * 0.34), s * 0.05, s * 0.03, 8)
	for sx: float in [-1.0, 1.0]:
		_eye1(head, Vector3(sx * s * 0.105, s * 0.035, s * 0.06), s * 0.025)
	_ell(bob, back, Vector3(0, s * 0.17, -s * 0.05), Vector3(s * 0.015, s * 0.12, s * 0.1), Vector3(-0.5, 0, 0), 8)
	_seg(bob, back, Vector3(0, 0, -s * 0.4), Vector3(0, s * 0.02, -s * 0.85), s * 0.1, s * 0.04, 8)
	tail = Node3D.new()
	tail.position = Vector3(0, s * 0.02, -s * 0.85)
	bob.add_child(tail)
	for sx: float in [-1.0, 1.0]:
		_ell(tail, back, Vector3(sx * s * 0.14, 0, -s * 0.03), Vector3(s * 0.16, s * 0.015, s * 0.07), Vector3(0, sx * 0.3, 0), 8)
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.13, -s * 0.06, s * 0.2)
		bob.add_child(pv)
		_ell(pv, back, Vector3(sx * s * 0.14, -s * 0.03, -s * 0.04), Vector3(s * 0.16, s * 0.015, s * 0.07), Vector3(0, sx * 0.4, 0), 8)
		wings.append([pv, sx])


## Sea turtle: domed patterned shell, a small head, four flippers (the front ones row)
func _build_sea_turtle(col: Color, acc: Color, s: float) -> void:
	var shell := skin(col)
	var plate := skin(acc)
	var skin_m := skin(col.lightened(0.3).lerp(acc, 0.3))
	_ell(bob, shell, Vector3(0, s * 0.04, 0), Vector3(s * 0.3, s * 0.12, s * 0.4), Vector3.ZERO, 14)
	_ell(bob, skin(col.lightened(0.6)), Vector3(0, -s * 0.03, 0), Vector3(s * 0.26, s * 0.06, s * 0.36), Vector3.ZERO, 10)
	for r in 3:
		var cols_n := 2 if r == 1 else 3
		for c in cols_n:
			var cx := (float(c) - (0.5 if r == 1 else 1.0)) * s * 0.16
			_ell(bob, plate, Vector3(cx, s * 0.135 - absf(cx) * 0.25, (1.0 - r) * s * 0.17), Vector3(s * 0.065, s * 0.02, s * 0.065), Vector3.ZERO, 8)
	head = Node3D.new()
	head.position = Vector3(0, s * 0.03, s * 0.42)
	bob.add_child(head)
	_ell(head, skin_m, Vector3.ZERO, Vector3(s * 0.075, s * 0.065, s * 0.1), Vector3.ZERO, 10)
	for sx: float in [-1.0, 1.0]:
		_eye1(head, Vector3(sx * s * 0.06, s * 0.03, s * 0.06), s * 0.02)
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.25, 0, s * 0.18)
		bob.add_child(pv)
		_ell(pv, skin_m, Vector3(sx * s * 0.2, 0, 0), Vector3(s * 0.24, s * 0.02, s * 0.07), Vector3(0, sx * 0.5, 0), 8)
		wings.append([pv, sx])
		_ell(bob, skin_m, Vector3(sx * s * 0.2, 0, -s * 0.3), Vector3(s * 0.1, s * 0.015, s * 0.05), Vector3(0, -sx * 0.5, 0), 8)
	_ell(bob, skin_m, Vector3(0, 0, -s * 0.42), Vector3(s * 0.03, s * 0.02, s * 0.07), Vector3.ZERO, 6)


## Small reef fish: a tall flat body with bright bands, fins and a waving tail
## ("fish_round": a round balloon fish)
func _build_reef_fish(col: Color, acc: Color, s: float) -> void:
	var body := skin(col)
	var band := skin(acc)
	var rnd := bool(sp.get("fish_round", false))
	var bw := s * (0.17 if rnd else 0.07)
	var bh := s * (0.17 if rnd else 0.14)
	var bl := s * (0.22 if rnd else 0.3)
	_ell(bob, body, Vector3.ZERO, Vector3(bw, bh, bl), Vector3.ZERO, 12)
	if not rnd:
		for i in 2:
			_ell(bob, band, Vector3(0, 0, s * (0.1 - i * 0.16)), Vector3(bw * 1.04, bh * 1.03, s * 0.035), Vector3.ZERO, 10)
		_ell(bob, band, Vector3(0, bh * 1.0, -s * 0.02), Vector3(s * 0.012, s * 0.1, s * 0.2), Vector3(-0.2, 0, 0), 8)
	else:
		for i in 6:
			var a := TAU * i / 6.0
			_ell(bob, band, Vector3(cos(a) * bw * 0.9, sin(a) * bh * 0.9, s * 0.04), Vector3(s * 0.02, s * 0.02, s * 0.02), Vector3.ZERO, 5)
	for sx: float in [-1.0, 1.0]:
		_eye1(bob, Vector3(sx * bw * 0.85, s * 0.04, bl * 0.65), s * 0.04)
		var pv := Node3D.new()
		pv.position = Vector3(sx * bw * 0.9, -s * 0.03, s * 0.08)
		bob.add_child(pv)
		_ell(pv, band, Vector3(sx * s * 0.05, 0, 0), Vector3(s * 0.06, s * 0.01, s * 0.05), Vector3(0, sx * 0.4, 0), 6)
		wings.append([pv, sx])
	tail = Node3D.new()
	tail.position = Vector3(0, 0, -bl * 0.9)
	bob.add_child(tail)
	_ell(tail, band, Vector3(0, 0, -s * 0.08), Vector3(s * 0.015, s * 0.13, s * 0.11), Vector3.ZERO, 8)


## Extra movement of the special animals (ears, trunks, second heads, tails)
func _animate_model(_delta: float) -> void:
	match str(sp.get("model", "")):
		"twin_giraffe":
			for i in ears.size():
				var hp: Node3D = ears[i]
				hp.rotation = Vector3(sin(t * 0.9 + i * 2.0) * 0.25, sin(t * 0.6 + i * 3.1) * 0.6, sin(t * 0.7 + i) * 0.15)
			if tail:
				tail.rotation.z = sin(t * 3.0) * 0.4
		"sail_elephant":
			for e: Node3D in ears:
				var sx := signf(e.position.x)
				e.rotation.y = sx * (0.15 + sin(t * 1.6) * 0.35)
			for td: Array in tendrils:
				var pv: Node3D = td[0]
				pv.rotation = Vector3(sin(t * 1.2 + float(td[1])) * 0.25 + 0.1, sin(t * 0.8 + float(td[1])) * 0.2, 0)
			if tail:
				tail.rotation.z = sin(t * 2.0) * 0.3
		"sea_cow", "mer_cow":
			for e: Node3D in ears:
				e.rotation.y = signf(e.position.x) * sin(t * 2.5) * 0.3
			if tail:
				tail.rotation.y = sin(t * (3.0 if str(sp["model"]) == "mer_cow" else 2.0)) * 0.45
		"capybara":
			_animate_capybara(_delta)
		"beast":
			for i in ears.size():
				var e: Node3D = ears[i]
				e.rotation.z = signf(e.position.x) * maxf(0.0, sin(t * 1.7 + i * 2.3)) * 0.35
			if tail:
				tail.rotation.y = sin(t * (6.0 if moving > 0.3 else 2.2)) * 0.45
		"dolphin":
			if tail:
				tail.rotation.x = sin(t * 4.0) * 0.3
		"reef_fish":
			if tail:
				tail.rotation.y = sin(t * 9.0) * 0.5
		"odd_frog":
			# the frill opens and closes; the throat sac pulses on its own (organs)
			for e: Node3D in ears:
				e.rotation.z = signf(e.position.x) * (0.2 + sin(t * 1.3) * 0.35)
		"bubble_bunny":
			var wob := 1.0 + sin(t * 2.3) * 0.04
			bob.scale = Vector3(wob, 1.0 / wob, wob)
			for e: Node3D in ears:
				e.rotation.x = sin(t * 3.0 + e.position.x * 30.0) * 0.2


# ================================================================== riding
## Animals bigger than the explorer (60 cm) can be ridden (3). Not sea animals, rooted ones or
## burrowers.
const RIDE_SIZE := 0.68               # (for the 90 cm explorer)
var ridden := false
## (Dec 18) your animal: "" wild, "follow" (walks after you), "stay" (left where you
## got off it: waits there), "call" whistled for (comes to you, then follows).
## Tame animals never run away and are never removed when you walk off.
var tame := ""


func set_tame(m: String) -> void:
	tame = m
	if state == "flee":
		state = "idle"
	if m == "stay":
		home = position
		target = position
		state = "idle"
		timer = 1.0
var _seat := -1.0


func rideable() -> bool:
	if water_mount():
		return true
	if size < RIDE_SIZE or aquatic() or plan in ["jelly", "sessile"]:
		return false
	return not (loc in ["sessile", "burrow", "swim"])


## Can it carry you across deep water (swimming)? Only some animals can (capybara, goose ...):
## on foot you can't go deeper than your hips.
func water_mount() -> bool:
	return bool(sp.get("water_mount", false))


## Does it fly / float when ridden (Space up, C down)?
func flies() -> bool:
	return plan in ["flyer", "skimmer", "floater", "gasbag"] or loc in ["wing", "hover"]


## Height of its back above its feet (where the rider sits): the top of the body, without the
## head and neck
func seat_height() -> float:
	if _seat >= 0.0:
		return _seat
	if fauna != null and fauna.meta.has("seat"):
		_seat = float(fauna.meta["seat"]) * (size / (float(sp["size"]) * SCALE))
		return _seat
	var top := size * 0.6
	var found := false
	for c in bob.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or (head and head.is_ancestor_of(mi)):
			continue
		var bb := (global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		var cy := bb.get_center().y
		# only the main body parts (wide ones), not thin spikes or antennas
		if bb.size.x > size * 0.25 and bb.size.z > size * 0.25:
			top = maxf(top, bb.end.y) if found else bb.end.y
			found = true
		elif not found:
			top = maxf(top, cy)
	_seat = top
	return _seat


func set_ridden(on: bool) -> void:
	ridden = on
	if on:
		set_shade(true)
		idle_mode = ""          # (it gets up: it can't lie or sit under you)
	else:
		# an animal you rode waits where you got off (it doesn't run away any more)
		if tame != "follow":
			tame = "stay"
		state = "idle"
		timer = 2.0
		moving = 0.0
		home = position
		target = position


## "" if the player may pick it up, otherwise the reason why not
func carry_reason() -> String:
	# any animal that is not bigger than you can be picked up (flying, swimming, crawling -
	# all of them); only things rooted to the ground or hidden in it can't
	if loc == "sessile":
		return "It is rooted to the ground."
	if loc == "burrow" and submerged > 0.5:
		return "It is hiding under the ground."
	if size > Explorer.HEIGHT:
		return "Bigger than you - far too heavy to carry (you can ride it if it is big enough)."
	return ""


## Lives in the water (needs the sea)?
func aquatic() -> bool:
	return plan in ["swimmer", "jelly"] or loc == "swim"


func set_held(on: bool) -> void:
	held = on
	if mad != "":
		_calm_down(1.0)
	rear_k = 0.0
	if on:
		state = "held"
		set_shade(true)
	else:
		state = "idle"
		timer = 1.5
		moving = 0.0
		scale = Vector3.ONE
		target = position


func _eyes(parent: Node3D, pos: Vector3, gap: float, r: float, glow: bool, acc: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		WorldProps.part(parent, WorldProps.sphere(r, 8, 4), _mat(acc if glow else Color("#101010"), glow, 2.0), pos + Vector3(sx * gap, 0, 0))
		if not glow:
			WorldProps.part(parent, WorldProps.sphere(r * 0.35, 6, 3), _mat(Color.WHITE, true, 1.0), pos + Vector3(sx * gap + r * 0.3, r * 0.4, r * 0.6))


func _build_walker(col: Color, acc: Color, glow: bool, s: float) -> void:
	var leg_len := s * (1.0 if bool(sp.get("long_legs", false)) else 0.5)
	var by := leg_len + s * 0.2
	var bm := _mat(col)
	WorldProps.part(bob, WorldProps.sphere(1.0, 14, 8), bm, Vector3(0, by, 0), Vector3.ZERO, Vector3(s * 0.55, s * 0.38, s * 0.85))
	# legs in pairs along the body
	var pairs := int(sp.get("legs", 2))
	var leg_m := _mat(col.darkened(0.3))
	for i in pairs:
		var z := 0.0 if pairs == 1 else lerpf(s * 0.45, -s * 0.45, float(i) / (pairs - 1))
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * s * 0.4, by - s * 0.1, z)
			bob.add_child(pv)
			var lr := s * 0.07
			WorldProps.part(pv, WorldProps.cyl(lr, lr * 0.8, leg_len + s * 0.1, 6), leg_m, Vector3(sx * s * 0.08, -(leg_len + s * 0.1) * 0.5, 0), Vector3(0, 0, sx * 0.25))
			legs.append([pv, (i % 2) * PI + (0.0 if sx < 0.0 else PI)])
	# head (on a neck for grazers)
	head = Node3D.new()
	bob.add_child(head)
	if bool(sp.get("neck", false)):
		WorldProps.part(bob, WorldProps.cyl(s * 0.09, s * 0.14, s * 0.9, 8), bm, Vector3(0, by + s * 0.45, s * 0.7), Vector3(-0.6, 0, 0))
		head.position = Vector3(0, by + s * 0.85, s * 1.0)
	else:
		head.position = Vector3(0, by + s * 0.12, s * 0.85)
	WorldProps.part(head, WorldProps.sphere(1.0, 12, 6), bm, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.26, s * 0.22, s * 0.3))
	_eyes(head, Vector3(0, s * 0.07, s * 0.22), s * 0.12, s * 0.055, glow, acc)
	if bool(sp.get("sideways", false)):      # crab claws
		for sx: float in [-1.0, 1.0]:
			WorldProps.part(head, WorldProps.sphere(1.0, 10, 5), _mat(col.lightened(0.1)), Vector3(sx * s * 0.35, -s * 0.05, s * 0.25), Vector3.ZERO, Vector3(s * 0.16, s * 0.12, s * 0.22))
	if bool(sp.get("tail", false)):
		tail = Node3D.new()
		tail.position = Vector3(0, by, -s * 0.8)
		bob.add_child(tail)
		WorldProps.part(tail, WorldProps.cyl(s * 0.02, s * 0.1, s * 1.2, 6), bm, Vector3(0, 0.1, -s * 0.55), Vector3(-1.3, 0, 0))
	# what grows on the back
	var back := str(sp.get("back", ""))
	var top := Vector3(0, by + s * 0.3, 0)
	match back:
		"crystals":
			for i in 4:
				WorldProps.part(bob, WorldProps.cyl(0.0, s * 0.08, s * 0.35, 6), _mat(acc, true, 1.8),
					top + Vector3(rng.randf_range(-0.2, 0.2) * s, s * 0.1, (i - 1.5) * s * 0.25), Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		"spikes":
			for i in 5:
				WorldProps.part(bob, WorldProps.cyl(0.0, s * 0.06, s * 0.5, 6), WorldProps.std(acc, 0.1, 0.2, Color("#7fd0ff"), 0.6, 0.85),
					top + Vector3(0, s * 0.15, (i - 2) * s * 0.22), Vector3(-0.3 + i * 0.15, 0, 0))
		"mushroom":
			WorldProps.part(bob, WorldProps.cyl(s * 0.08, s * 0.1, s * 0.3, 8), _mat(Color("#e8dccc")), top + Vector3(0, s * 0.1, 0))
			WorldProps.part(bob, WorldProps.sphere(1.0, 14, 6, true), _mat(acc, true, 0.5), top + Vector3(0, s * 0.25, 0), Vector3.ZERO, Vector3(s * 0.5, s * 0.3, s * 0.5))
		"shell":
			WorldProps.part(bob, WorldProps.sphere(1.0, 14, 6, true), _mat(col.lightened(0.15)), Vector3(0, by - s * 0.02, 0), Vector3.ZERO, Vector3(s * 0.62, s * 0.4, s * 0.8))
			for i in 3:
				WorldProps.part(bob, WorldProps.torus(s * 0.25 + i * s * 0.12, s * 0.28 + i * s * 0.12, 16), _mat(acc), Vector3(0, by + s * 0.3 - i * s * 0.1, 0), Vector3.ZERO, Vector3(1.0, 1.0, 1.25))
		"leaves":
			for i in 5:
				WorldProps.part(bob, WorldProps.sphere(1.0, 8, 4), _mat(acc.darkened(0.3)), top + Vector3(0, 0, (i - 2) * s * 0.25), Vector3(0, 0, (i % 2 * 2 - 1) * 0.6), Vector3(s * 0.4, s * 0.03, s * 0.14))
		"cracks":
			for i in 3:
				WorldProps.part(bob, WorldProps.torus(s * 0.5, s * 0.56, 16), _mat(acc, true, 3.0), Vector3(0, by, (i - 1) * s * 0.35), Vector3(PI / 2, 0, 0), Vector3(1.0, 1.0, 0.7))
		"rod":
			WorldProps.part(head, WorldProps.cyl(s * 0.025, s * 0.03, s * 0.7, 6), WorldProps.std(Color("#b0b8c8"), 0.3, 0.9), Vector3(0, s * 0.45, 0))
			WorldProps.part(head, WorldProps.sphere(s * 0.08, 8, 4), _mat(acc, true, 3.0), Vector3(0, s * 0.82, 0))
		"fur":
			# thick insulating coat: many soft tufts over the body
			var fm := _mat(col.lightened(0.08))
			for i in 26:
				var a := rng.randf() * TAU
				var z := rng.randf_range(-0.75, 0.75)
				var p := Vector3(cos(a) * s * 0.5, by + sin(a) * s * 0.32 + s * 0.06, z * s * 0.8)
				if p.y < by - s * 0.15:
					continue
				WorldProps.part(bob, WorldProps.sphere(1.0, 8, 5), fm, p, Vector3.ZERO, Vector3.ONE * s * rng.randf_range(0.14, 0.22))
		"plates":
			# overlapping mineral plates with hot glowing seams
			var pm := WorldProps.std(col.lightened(0.1), 0.45, 0.4)
			for i in 5:
				var z2 := (i - 2) * s * 0.3
				WorldProps.part(bob, WorldProps.sphere(1.0, 12, 5, true), pm, Vector3(0, by + s * 0.12, z2), Vector3(-0.15 + i * 0.07, 0, 0), Vector3(s * 0.55, s * 0.32, s * 0.24))
				WorldProps.part(bob, WorldProps.torus(s * 0.42, s * 0.46, 14), WorldProps.std(acc, 0.4, 0.0, acc, 2.5), Vector3(0, by + s * 0.05, z2 + s * 0.12), Vector3(PI / 2, 0, 0), Vector3(1.0, 1.0, 0.6))
		"antlers":
			for sx: float in [-1.0, 1.0]:
				var a := Node3D.new()
				a.position = Vector3(sx * s * 0.12, s * 0.15, 0)
				a.rotation = Vector3(-0.3, 0, -sx * 0.5)
				head.add_child(a)
				var cm := WorldProps.std(acc, 0.05, 0.2, Color("#ffe6a0"), 1.6, 0.85)
				WorldProps.part(a, WorldProps.cyl(0.0, s * 0.05, s * 0.8, 6), cm, Vector3(0, s * 0.4, 0))
				WorldProps.part(a, WorldProps.cyl(0.0, s * 0.035, s * 0.45, 6), cm, Vector3(sx * s * 0.12, s * 0.45, 0), Vector3(0, 0, -sx * 0.7))


func _build_hopper(col: Color, acc: Color, glow: bool, s: float) -> void:
	var bm := _mat(col)
	WorldProps.part(bob, WorldProps.sphere(1.0, 16, 8), bm, Vector3(0, s * 0.5, 0), Vector3.ZERO, Vector3(s * 0.5, s * 0.46, s * 0.52))
	head = Node3D.new()
	head.position = Vector3(0, s * 0.62, s * 0.3)
	bob.add_child(head)
	_eyes(head, Vector3(0, 0, s * 0.18), s * 0.15, s * 0.07, glow, acc)
	for sx: float in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(sx * s * 0.2, s * 0.85, 0)
		bob.add_child(e)
		if str(sp.get("ears", "")) == "antennae":
			WorldProps.part(e, WorldProps.cyl(s * 0.015, s * 0.02, s * 0.7, 5), _mat(col.darkened(0.2)), Vector3(0, s * 0.35, 0), Vector3(0, 0, -sx * 0.3))
			WorldProps.part(e, WorldProps.sphere(s * 0.07, 8, 4), _mat(acc, true, 2.5), Vector3(-sx * s * 0.1, s * 0.7, 0))
		else:
			WorldProps.part(e, WorldProps.sphere(1.0, 10, 5), _mat(col), Vector3(0, s * 0.3, 0), Vector3(0, 0, -sx * 0.25), Vector3(s * 0.09, s * 0.35, s * 0.05))
			WorldProps.part(e, WorldProps.sphere(1.0, 8, 4), _mat(acc), Vector3(0, s * 0.3, s * 0.02), Vector3(0, 0, -sx * 0.25), Vector3(s * 0.05, s * 0.26, s * 0.04))
		ears.append(e)
		WorldProps.part(bob, WorldProps.sphere(1.0, 8, 4), _mat(col.darkened(0.15)), Vector3(sx * s * 0.22, s * 0.08, s * 0.12), Vector3.ZERO, Vector3(s * 0.12, s * 0.08, s * 0.2))


func _build_floater(col: Color, acc: Color, s: float) -> void:
	var dome := ExploreShaders.nature(col, col, 1.4, 0.0, 0.5, 0.3)
	WorldProps.part(bob, WorldProps.sphere(1.0, 16, 8, true), dome, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.55, s * 0.5, s * 0.55))
	WorldProps.part(bob, WorldProps.sphere(s * 0.22, 10, 5), WorldProps.std(acc, 0.3, 0.0, acc, 2.5), Vector3(0, s * 0.18, 0))
	for i in 7:
		var a := TAU * i / 7.0
		var pv := Node3D.new()
		pv.position = Vector3(cos(a) * s * 0.38, 0, sin(a) * s * 0.38)
		bob.add_child(pv)
		var l := s * rng.randf_range(0.6, 1.1)
		WorldProps.part(pv, WorldProps.cyl(s * 0.015, s * 0.035, l, 5), WorldProps.std(col, 0.4, 0.0, col, 1.2, 0.8), Vector3(0, -l * 0.5, 0))
		tendrils.append([pv, a])
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.9
	light.omni_range = 5.0
	light.position = Vector3(0, s * 0.1, 0)
	bob.add_child(light)


func _build_flyer(col: Color, acc: Color, glow: bool, s: float) -> void:
	var bm := _mat(col)
	WorldProps.part(bob, WorldProps.sphere(1.0, 10, 6), bm, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.16, s * 0.14, s * 0.45))
	head = Node3D.new()
	head.position = Vector3(0, s * 0.04, s * 0.4)
	bob.add_child(head)
	WorldProps.part(head, WorldProps.sphere(s * 0.12, 8, 4), bm, Vector3.ZERO)
	_eyes(head, Vector3(0, s * 0.04, s * 0.08), s * 0.06, s * 0.035, glow, acc)
	var wm := WorldProps.std(acc, 0.5, 0.0, acc if glow else Color.BLACK, 1.5, 0.9)
	for sx: float in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.12, s * 0.05, 0)
		bob.add_child(pv)
		WorldProps.part(pv, WorldProps.sphere(1.0, 10, 4), wm, Vector3(sx * s * 0.5, 0, 0), Vector3.ZERO, Vector3(s * 0.5, s * 0.02, s * 0.32))
		wings.append([pv, sx])
	WorldProps.part(bob, WorldProps.sphere(1.0, 8, 4), wm, Vector3(0, 0, -s * 0.5), Vector3.ZERO, Vector3(s * 0.2, s * 0.02, s * 0.25))


func _build_swimmer(col: Color, acc: Color, s: float) -> void:
	var bm := WorldProps.std(col, 0.3, 0.1)
	WorldProps.part(bob, WorldProps.sphere(1.0, 14, 6), bm, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.35, s * 0.1, s * 0.55))
	for sx: float in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.25, 0, 0)
		bob.add_child(pv)
		WorldProps.part(pv, WorldProps.sphere(1.0, 10, 4), bm, Vector3(sx * s * 0.45, 0, -s * 0.05), Vector3(0, sx * 0.4, 0), Vector3(s * 0.55, s * 0.04, s * 0.3))
		WorldProps.part(pv, WorldProps.sphere(s * 0.05, 6, 3), WorldProps.std(acc, 0.3, 0.0, acc, 2.5), Vector3(sx * s * 0.7, s * 0.03, -s * 0.05))
		wings.append([pv, sx])
	WorldProps.part(bob, WorldProps.cyl(s * 0.005, s * 0.03, s * 1.0, 5), bm, Vector3(0, 0, -s * 0.9), Vector3(PI / 2, 0, 0))
	_eyes(bob, Vector3(0, s * 0.06, s * 0.45), s * 0.12, s * 0.04, true, acc)


# ---------------------------------------------------------------- new alien body plans
## Many-legged crawler: a chain of plated segments, a pair of short legs on each, feelers
func _build_crawler(col: Color, acc: Color, glow: bool, s: float) -> void:
	var count := int(sp.get("segments", 7))
	var bm := _mat(col)
	var plate := _mat(col.lightened(0.12))
	for i in count:
		var sg := Node3D.new()
		var r := s * (0.2 - absf(i - count * 0.3) * 0.012)
		sg.position = Vector3(0, s * 0.22, s * 0.45 - i * s * 0.2)
		sg.set_meta("y0", sg.position.y)
		bob.add_child(sg)
		segs.append(sg)
		WorldProps.part(sg, WorldProps.sphere(1.0, 12, 6), bm, Vector3.ZERO, Vector3.ZERO, Vector3(r * 1.2, r * 0.8, r * 1.1))
		WorldProps.part(sg, WorldProps.sphere(1.0, 12, 6, true), plate, Vector3(0, r * 0.25, 0), Vector3.ZERO, Vector3(r * 1.3, r * 0.7, r * 1.0))
		if glow and i % 2 == 1:
			var o := WorldProps.part(sg, WorldProps.sphere(1.0, 8, 4), WorldProps.std(acc, 0.4, 0.0, acc, 2.5), Vector3(0, r * 0.75, 0), Vector3.ZERO, Vector3.ONE * r * 0.25)
			organs.append([o, r * 0.25, float(i)])
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * r * 0.9, 0, 0)
			sg.add_child(pv)
			WorldProps.part(pv, WorldProps.cyl(r * 0.08, r * 0.12, r * 1.6, 5), _mat(col.darkened(0.35)), Vector3(sx * r * 0.5, -r * 0.5, 0), Vector3(0, 0, sx * 0.9))
			legs.append([pv, i * 0.9 + (0.0 if sx < 0.0 else PI)])
	head = segs[0]
	_eyes(head, Vector3(0, s * 0.06, s * 0.2), s * 0.07, s * 0.035, glow, acc)
	for sx: float in [-1.0, 1.0]:
		WorldProps.part(head, WorldProps.cyl(s * 0.008, s * 0.015, s * 0.6, 4), bm, Vector3(sx * s * 0.08, s * 0.15, s * 0.42), Vector3(1.0, 0, -sx * 0.4))


## Floating organism: a see-through gas sac with glowing organs, fin membranes and long tendrils
func _build_gasbag(col: Color, acc: Color, s: float) -> void:
	var sac := WorldProps.std(col, 0.15, 0.0, col.darkened(0.4), 0.6, 0.55)
	WorldProps.part(bob, WorldProps.sphere(1.0, 20, 12), sac, Vector3(0, s * 0.3, 0), Vector3.ZERO, Vector3(s * 0.7, s * 0.6, s * 0.8))
	for i in 3:
		var o := WorldProps.part(bob, WorldProps.sphere(1.0, 10, 5), WorldProps.std(acc, 0.3, 0.0, acc, 3.0),
			Vector3(rng.randf_range(-0.2, 0.2) * s, s * (0.15 + i * 0.12), rng.randf_range(-0.2, 0.2) * s), Vector3.ZERO, Vector3.ONE * s * 0.13)
		organs.append([o, s * 0.13, float(i) * 1.7])
	# ridge of membrane fins
	for sx: float in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.position = Vector3(sx * s * 0.55, s * 0.25, 0)
		bob.add_child(pv)
		WorldProps.part(pv, WorldProps.sphere(1.0, 12, 4), WorldProps.std(acc.lerp(col, 0.5), 0.3, 0.0, acc, 0.4, 0.6), Vector3(sx * s * 0.35, 0, 0), Vector3.ZERO, Vector3(s * 0.45, s * 0.02, s * 0.5))
		wings.append([pv, sx])
	for i in 9:
		var a := TAU * i / 9.0
		var pv := Node3D.new()
		pv.position = Vector3(cos(a) * s * 0.35, -s * 0.15, sin(a) * s * 0.35)
		bob.add_child(pv)
		var l := s * rng.randf_range(1.0, 2.2)
		WorldProps.part(pv, WorldProps.cyl(s * 0.01, s * 0.03, l, 4), WorldProps.std(col.darkened(0.2), 0.4, 0.0, acc, 0.5, 0.8), Vector3(0, -l * 0.5, 0))
		WorldProps.part(pv, WorldProps.sphere(s * 0.035, 6, 3), WorldProps.std(acc, 0.3, 0.0, acc, 3.0), Vector3(0, -l, 0))
		tendrils.append([pv, a])
	var light := OmniLight3D.new()
	light.light_color = acc
	light.light_energy = 0.7
	light.omni_range = 5.0
	bob.add_child(light)


## Tall walker on three long jointed legs, body high above the ground, sensor stalk on top
func _build_tripod(col: Color, acc: Color, glow: bool, s: float) -> void:
	var leg_len := s * 1.6
	var bm := _mat(col)
	WorldProps.part(bob, WorldProps.sphere(1.0, 16, 8), bm, Vector3(0, leg_len, 0), Vector3.ZERO, Vector3(s * 0.45, s * 0.3, s * 0.45))
	WorldProps.part(bob, WorldProps.sphere(1.0, 16, 8, true), _mat(col.lightened(0.15)), Vector3(0, leg_len + s * 0.05, 0), Vector3.ZERO, Vector3(s * 0.5, s * 0.25, s * 0.5))
	for i in 3:
		var a := TAU * i / 3.0
		var pv := Node3D.new()
		pv.position = Vector3(cos(a) * s * 0.3, leg_len, sin(a) * s * 0.3)
		pv.rotation.y = -a
		bob.add_child(pv)
		var lm := _mat(col.darkened(0.25))
		WorldProps.part(pv, WorldProps.cyl(s * 0.04, s * 0.06, leg_len * 0.6, 6), lm, Vector3(s * 0.25, -leg_len * 0.2, 0), Vector3(0, 0, 0.9))
		WorldProps.part(pv, WorldProps.sphere(s * 0.07, 8, 4), _mat(acc) if not glow else WorldProps.std(acc, 0.4, 0.0, acc, 1.5), Vector3(s * 0.5, -leg_len * 0.38, 0))
		WorldProps.part(pv, WorldProps.cyl(s * 0.02, s * 0.04, leg_len * 0.75, 6), lm, Vector3(s * 0.55, -leg_len * 0.72, 0), Vector3(0, 0, -0.15))
		legs.append([pv, i * TAU / 3.0])
	head = Node3D.new()
	head.position = Vector3(0, leg_len + s * 0.3, 0)
	bob.add_child(head)
	WorldProps.part(head, WorldProps.cyl(s * 0.03, s * 0.04, s * 0.5, 6), bm, Vector3(0, s * 0.25, 0))
	WorldProps.part(head, WorldProps.sphere(1.0, 12, 6), bm, Vector3(0, s * 0.55, s * 0.05), Vector3.ZERO, Vector3(s * 0.16, s * 0.12, s * 0.2))
	_eyes(head, Vector3(0, s * 0.58, s * 0.2), s * 0.07, s * 0.04, glow, acc)
	if bool(sp.get("crown", false)):
		WorldProps.part(head, WorldProps.sphere(1.0, 14, 6, true), WorldProps.std(acc, 0.5, 0.0, acc, 0.8), Vector3(0, s * 0.68, 0), Vector3.ZERO, Vector3(s * 0.35, s * 0.15, s * 0.35))


## Flyer with two pairs of wings and a long tail filament
func _build_skimmer(col: Color, acc: Color, glow: bool, s: float) -> void:
	var bm := _mat(col)
	WorldProps.part(bob, WorldProps.sphere(1.0, 12, 6), bm, Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.1, s * 0.09, s * 0.5))
	head = Node3D.new()
	head.position = Vector3(0, 0, s * 0.45)
	bob.add_child(head)
	WorldProps.part(head, WorldProps.sphere(s * 0.09, 8, 4), bm, Vector3.ZERO)
	_eyes(head, Vector3(0, s * 0.03, s * 0.05), s * 0.05, s * 0.03, true, acc)
	var wm := WorldProps.std(acc, 0.2, 0.0, acc if glow else Color.BLACK, 1.2, 0.55)
	for pair in 2:
		for sx: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * s * 0.08, s * 0.03, s * (0.15 - pair * 0.3))
			bob.add_child(pv)
			WorldProps.part(pv, WorldProps.sphere(1.0, 10, 4), wm, Vector3(sx * s * 0.42, 0, 0), Vector3(0, sx * (0.2 + pair * 0.2), 0), Vector3(s * 0.45, s * 0.015, s * 0.16))
			wings.append([pv, sx, pair * PI * 0.6])
	tail = Node3D.new()
	tail.position = Vector3(0, 0, -s * 0.5)
	bob.add_child(tail)
	WorldProps.part(tail, WorldProps.cyl(s * 0.004, s * 0.02, s * 1.2, 4), bm, Vector3(0, 0, -s * 0.6), Vector3(PI / 2, 0, 0))
	WorldProps.part(tail, WorldProps.sphere(s * 0.05, 6, 3), WorldProps.std(acc, 0.3, 0.0, acc, 2.5), Vector3(0, 0, -s * 1.2))


## Glowing sea organism: a pulsing bell with frilly tentacles
func _build_jelly(col: Color, acc: Color, s: float) -> void:
	WorldProps.part(bob, WorldProps.sphere(1.0, 18, 8, true), WorldProps.std(col, 0.1, 0.0, col, 1.2, 0.6), Vector3.ZERO, Vector3.ZERO, Vector3(s * 0.6, s * 0.45, s * 0.6))
	var o := WorldProps.part(bob, WorldProps.sphere(1.0, 10, 5), WorldProps.std(acc, 0.3, 0.0, acc, 3.5), Vector3(0, s * 0.15, 0), Vector3.ZERO, Vector3.ONE * s * 0.18)
	organs.append([o, s * 0.18, 0.0])
	for i in 10:
		var a := TAU * i / 10.0
		var pv := Node3D.new()
		pv.position = Vector3(cos(a) * s * 0.45, 0, sin(a) * s * 0.45)
		bob.add_child(pv)
		var l := s * rng.randf_range(0.9, 1.8)
		WorldProps.part(pv, WorldProps.cyl(s * 0.008, s * 0.025, l, 4), WorldProps.std(acc, 0.3, 0.0, acc, 1.5, 0.75), Vector3(0, -l * 0.5, 0))
		tendrils.append([pv, a])


# ================================================================== behaviour
var wet_t := 0.0
var was_wet := false


## Water reacts to animals near you: rings and a small wake where they swim at the surface or
## wade through shallow water / rivers, a splash when they run into the water
var _wfx_t := 0.0
func _water_fx(delta: float, how: String) -> void:
	wet_t -= delta
	# (standing still, or on a planet without water: nothing splashes)
	if moving < 0.05 and not was_wet:
		return
	_wfx_t -= delta
	if _wfx_t > 0.0:
		return
	_wfx_t = 0.1
	var u := position.normalized()
	var h := world.terrain.height(u)
	var surf := -INF
	if world.water != null and h < world.water_level:
		surf = world.water_level
	var rs := world.terrain.river_surface(u)
	if rs > h:
		surf = maxf(surf, rs)
	var wet := surf > -INF and position.length() < world.radius + surf + 0.25 * SCALE * 8.0 and how != "flyer"
	var body := clampf(size * SCALE, 0.05, 1.0)
	if wet and not was_wet and moving > 0.3:
		world.splash(position, body * 0.8)
	was_wet = wet
	if wet and moving > 0.25 and wet_t <= 0.0:
		wet_t = 0.35
		var at_surface := position.length() > world.radius + surf - 0.6
		if at_surface:
			if surf == world.water_level:
				world.add_ripple(position, 0.08 + body * 0.4, 0.15 + body)
			else:
				Effects.splash(world, u * (world.radius + surf), u, body * 0.3)


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	_vt += delta
	if _vt > 0.12:
		vel_now = (position - _vp) / _vt
		_vp = position
		_vt = 0.0
	Prof.add("wildlife", _pt)
var _vt := 0.0


func _update_frame(delta: float) -> void:
	t += delta
	if ridden:
		# the rider steers (ExploreScreen._update_ride sets position, heading and pace)
		_animate(delta)
		return
	if held:
		# wriggles, looks around, flaps - the ExploreScreen holds it in front of the camera
		moving = 0.6 + 0.4 * sin(t * 3.0)
		_animate(delta)
		return
	var pp := world.player_pos()
	# far away: hidden and paused (faster)
	var dist2 := position.distance_squared_to(pp)
	# small animals disappear sooner than big ones (you can't see a mouse at 60 m anyway)
	var vis_r := clampf(28.0 + size * 70.0, 28.0, 85.0) * maxf(world.detail_k, 0.7)
	var far := dist2 > vis_r * vis_r
	visible = not far
	if far and tame != "follow" and tame != "call":
		return
	# medium distance: think and move only every third frame (with the time saved up)
	# further away: think and move less often (every 3rd frame from 18 m, every 6th from 38 m)
	# (Dec 26: from 11 m every other frame)
	if SphereWorld.optimize and (dist2 > 11.0 * 11.0 or (tame == "" and out_of_sight())):
		lod_skip += 1
		lod_dt += delta
		if lod_skip % (6 if dist2 > 38.0 * 38.0 else (3 if dist2 > 18.0 * 18.0 or (tame == "" and out_of_sight()) else 2)) != 0:
			return
		delta = lod_dt
	lod_dt = 0.0
	custom_basis = false
	_ecosystem(delta, pp)
	var how := plan
	if plan == "xeno":
		how = {"legs": "walker", "radial": "walker", "crawl": "walker", "hover": "floater", "wing": "flyer",
			"swim": "swimmer", "burrow": "burrow", "climb": "climb", "sessile": "sessile"}.get(loc, "walker")
	if _resting() and tame == "" and state != "flee":
		how = "rest"
	if how in ["swimmer", "jelly"] and world.terrain.height(position.normalized()) > world.water_level - 0.5:
		how = "stranded"
	match how:
		"stranded":
			_stranded(delta)
		"walker", "hopper", "crawler", "tripod":
			_ground(delta, pp)
		"floater", "gasbag":
			_float(delta, pp)
		"flyer", "skimmer":
			_fly(delta, pp)
		"swimmer", "jelly":
			_swim(delta)
		"burrow":
			_burrow(delta, pp)
		"climb":
			_climb(delta, pp)
		"sessile":
			_sessile(delta, pp)
		"rest":
			moving = move_toward(moving, 0.0, delta * 2.0)
			idle_mode = "rest"
	if world.flood and world.flood.busy() and how in ["walker", "hopper", "crawler", "tripod", "rest"]:
		_in_flood(delta)
	if dist2 < 30.0 * 30.0:
		_water_fx(delta, how)
	if custom_basis:
		_animate(delta)
		return
	# stand upright on the curved ground and face the heading
	var u := position.normalized()
	var h := heading - u * heading.dot(u)
	if h.length() > 0.01:
		heading = h.normalized()
	var bz := basis
	if bz.y.dot(u) < 0.99999 or bz.z.dot(heading) < 0.9999:
		var want := Basis(u.cross(heading).normalized(), u, heading).orthonormalized()
		var cur := bz.orthonormalized()
		if cur.determinant() < 0.0:
			basis = want                              # (a mirrored basis can't be blended)
		else:
			basis = cur.slerp(want, minf(1.0, delta * 5.0))
	if bool(sp.get("sideways", false)):
		body.rotation.y = PI / 2
	_animate(delta)


## Turn smoothly towards a direction along the ground
func _face(dir: Vector3, delta: float) -> void:
	var u := position.normalized()
	var d := dir - u * dir.dot(u)
	if d.length() > 0.01:
		heading = heading.lerp(d.normalized(), minf(1.0, delta * 4.0)).normalized()


## A point about `dist` metres from p along the ground
func _near(p: Vector3, dist: float) -> Vector3:
	var u := p.normalized()
	var b := SphereTerrain.surface_basis(u, rng.randf() * TAU)
	return world.ground_point(u.rotated(b.x, dist / world.radius))


func _walkable(p: Vector3) -> bool:
	var h := world.terrain.height(p.normalized())
	# your swimming mounts go through any water to reach you
	if tame != "" and water_mount() and world.water_level > -900.0 and h < world.water_level:
		return true
	if bool(sp.get("amphibious", false)) and world.water_level > -900.0 and str(world.biome["water"]) == "ocean":
		# (capybaras swim: shallow sea and lakes are fine, not the open deep sea)
		return h > world.water_level - 3.0 and world.terrain.slope(p) < 0.45
	if world.water_level > -900.0 and str(world.biome["water"]) == "ocean":
		if bool(sp.get("sideways", false)):      # crabs stay on the beach
			return h > world.water_level - 0.3 and h < world.water_level + 2.5
		return h > world.water_level + 0.3
	if world.water_level > -900.0 and str(world.biome["water"]) == "lava" and h < world.water_level + 0.2:
		return false
	return world.terrain.slope(p) < 0.4


func _pick_target(radius: float) -> void:
	want_feed = false
	if bool(sp.get("amphibious", false)):
		var in_water := swim_k > 0.5
		if rng.randf() < (0.55 if in_water else 0.22):
			# swimmers head back to the shore; walkers go into the water for a while
			for i in 14:
				var p := _near(position, rng.randf_range(3.0, 14.0))
				var hp := world.terrain.height(p.normalized())
				var wet := world.swim_surface(p) > -INF and world.swim_surface(p) > world.radius + hp + size * 0.6
				if wet != in_water and _walkable(p):
					target = p
					state = "move"
					return
	# often walk to something to eat or drink nearby: a plant, a mineral crust, the shore
	if rng.randf() < 0.4:
		var f := world.feed_near(home, radius + 6.0)
		if f != Vector3.ZERO and _walkable(f):
			target = f + (position - f).normalized() * size * 0.6
			state = "move"
			want_feed = true
			return
	for i in 12:
		var p := _near(home, rng.randf_range(1.0, radius))
		if _walkable(p):
			target = p
			state = "move"
			return
	target = home
	state = "move"


## (Dec 23) the ground under a standing animal and whether the way is free are not worked out
## again in every frame: that was two thirds of what the animals cost
var _gr := 0.0                   # ground radius under it
var _gr_at := Vector3.ZERO       # ... where that was worked out
var _gr_t := 0.0
var _way_t := 0.0
var _swim_t := 0.0
var _swim_r := -INF


# ================================================================== temper (Dec 24)
## Every species has its temper (Nature): shy ones watch you, then run; calm ones let you come;
## curious ones come to you; big and hunting ones warn you - and charge when you don't listen.
var temper := "shy"
var alert_t := 0.0               # it has noticed you and watches
var cracks := 0                  # orbs it has broken (see Orbs): one or two more hold it
var crack_at := -99.0
var mad := ""                    # "", "warn", "go", "cool"
var mad_t := 0.0
var mad_dir := Vector3.ZERO
var mad_hit := false
var _calm_t := 0.0               # leaves you alone for a while after an attack
var rear_k := 0.0                # rears up to warn you
var spring := 0.0                # height of a pounce (m)
var _dust_t := 0.0
var vel_now := Vector3.ZERO      # how it really moves (m/s): an orb has to be thrown ahead of it
var _vp := Vector3.ZERO


## How loud and visible you are: sneaking (Ctrl) lets you come twice as close, running doesn't
func _notice() -> float:
	var v := world.player_speed()
	return 0.5 if v < 1.7 else (1.7 if v > 4.6 else 1.0)


func _wary(delta: float, pp: Vector3, to_player: Vector3, d: float) -> void:
	var k := _notice()
	if heading.dot(to_player) < -0.35 * d:
		k *= 0.65                             # (it has no eyes in its back)
	var near := lerpf(9.0, 5.5, bold) * k + size * 0.6
	match temper:
		"calm":
			if state != "flee" and d < 3.0 + size and world.player_speed() > 4.6:
				_run_off(pp, 4.0)
			elif d < 5.0 and state == "idle":
				_face(to_player, delta * 0.5)
				timer = maxf(timer, 0.4)
		"curious":
			if world.player_speed() > 4.6 and d < 6.0 and state != "flee":
				_run_off(pp, 7.0)
			elif d < 15.0 and d > 2.6 + size and state != "flee" and world.player_speed() < 3.4:
				if state == "idle":
					timer -= delta * 2.0
					if timer <= 0.0:
						target = pp - to_player.normalized() * (2.3 + size)
						state = "move"
			elif d <= 2.6 + size and state != "flee":
				state = "idle"
				timer = maxf(timer, 0.8)
				idle_mode = "look"
				_face(to_player, delta)
		_:
			if state == "flee":
				if d > near * 2.6 + 6.0:
					state = "idle"
					timer = rng.randf_range(1.5, 3.5)
					idle_mode = "look"
				elif position.distance_to(target) < 1.2:
					_run_off(pp, 14.0)
			elif d < near:
				# it stops, lifts its head and looks at you - hold still now
				if alert_t <= 0.0:
					state = "idle"
					idle_mode = "look"
				alert_t += delta
				timer = maxf(timer, 0.5)
				_face(to_player, delta * 1.5)
				if d < near * 0.55 or (alert_t > lerpf(0.4, 1.5, bold) and world.player_speed() > 0.6):
					_run_off(pp, 14.0)
			else:
				alert_t = maxf(0.0, alert_t - delta * 0.4)


## It broke an orb: a shy one runs for it ...
func scare() -> void:
	if loc == "sessile" or aquatic():
		return
	_run_off(world.player_pos(), 16.0)


## ... a dangerous one comes for you at once
func enrage() -> void:
	if mad == "" and Nature.DANGER.has(species_id):
		mad = "warn"
		world.mad_count += 1
		world.play_sfx(str(MAD_SOUND.get(species_id, "snarl")), 1.0, position, 10.0)
		world.warned.emit(self)
	if mad == "warn":
		mad_t = minf(maxf(mad_t, 0.45), 0.6)
	_calm_t = 0.0


func _run_off(pp: Vector3, far: float) -> void:
	var u := position.normalized()
	var away := position - pp
	away = (away - u * away.dot(u)).normalized()
	if away.length() < 0.5:
		away = heading
	target = world.ground_point(position + away * far)
	for a: float in [0.0, 0.5, -0.5, 1.1, -1.1, 1.8, -1.8]:
		var q := world.ground_point(position + away.rotated(u, a + rng.randf_range(-0.25, 0.25)) * far * rng.randf_range(0.8, 1.2))
		if _walkable(q):
			target = q
			break
	state = "flee"
	idle_mode = ""
	alert_t = 0.0


const MAD_SOUND := {"moss_bear": "roar", "mushroom_boar": "grunt", "sail_elephant": "trumpet", "gloom_baboon": "screech", "storm_yak": "growl", "basalt_ram": "grunt",
	"drift_hulk": "roar", "frost_stag": "grunt", "rockhorn_goat": "grunt", "crater_maw": "growl", "ash_hunter": "hiss", "hyphal_stalker": "hiss", "glacia_gen_7": "hiss", "solara_gen_7": "hiss", "thunderback": "growl"}

## Warn, then charge. Returns true while the animal is busy with you. The charge goes where you
## stood: step aside and it runs past.
func _angry(delta: float, pp: Vector3, to_player: Vector3, d: float) -> bool:
	var dg: Array = Nature.DANGER[species_id]
	var how := str(dg[0])
	var reach_r := float(dg[2]) + size * 1.4
	mad_t -= delta
	_calm_t -= delta
	rear_k = move_toward(rear_k, 1.0 if mad == "warn" else 0.0, delta * 3.0)
	match mad:
		"":
			if _calm_t > 0.0 or not world.prey_ok or d > reach_r * (0.8 if _notice() < 0.6 else 1.0) or world.mad_count >= 2:
				return false
			mad = "warn"
			mad_t = 1.5 if how != "snap" else 0.9
			world.mad_count += 1
			world.play_sfx(str(MAD_SOUND.get(species_id, "snarl")), clampf(0.5 + size * 0.4, 0.5, 1.0), position, 10.0)
			world.warned.emit(self)
		"warn":
			moving = move_toward(moving, 0.0, delta * 4.0)
			_face(to_player, delta * 1.8)
			idle_mode = "x"
			if how == "snap":
				_dust_t -= delta
				if _dust_t <= 0.0:
					_dust_t = 0.15
					Effects.dust(world, position, position.normalized(), Color(0.5, 0.46, 0.42), 0.4)
			if d > reach_r * 1.5 or not world.prey_ok:
				_calm_down(1.5)
			elif mad_t <= 0.0:
				if how == "throw":
					world.throw_fruit(position + position.normalized() * size * 0.9, float(dg[1]), self)
					mad = "cool"
					mad_t = 1.8
				else:
					mad = "go"
					mad_t = 1.9 if how == "charge" else (0.62 if how == "pounce" else 0.5)
					mad_hit = false
					var u0 := position.normalized()
					mad_dir = to_player + world.player_velocity() * 0.25
					mad_dir = (mad_dir - u0 * mad_dir.dot(u0)).normalized()
					if how == "charge":
						world.play_sfx("gallop", 0.9, position, 9.0)
					burrow_t = 3.0
					submerged = 0.0
		"go":
			var u := position.normalized()
			var td := (to_player - u * to_player.dot(u)).normalized()
			mad_dir = (mad_dir + td * delta * 0.7).normalized()
			mad_dir = (mad_dir - u * mad_dir.dot(u)).normalized()
			var v := 8.4 if how == "charge" else (9.5 if how == "pounce" else 2.0)
			var nxt := world.ground_point(position + mad_dir * v * delta)
			if _walkable(nxt) and not world.walk_blocked(nxt):
				position = nxt
			else:
				mad_t = minf(mad_t, 0.0)          # (ran into a rock or to the water's edge)
				if how == "charge" and not mad_hit:
					world.play_sfx("thud", 0.8, position, 8.0)
			spring = sin(clampf(1.0 - mad_t / 0.62, 0.0, 1.0) * PI) * 1.1 if how == "pounce" else 0.0
			heading = mad_dir
			moving = 1.0
			_dust_t -= delta
			if _dust_t <= 0.0:
				_dust_t = 0.09
				Effects.dust(world, position, u, Color(0.62, 0.55, 0.45), 0.3 + size * 0.5)
			if not mad_hit and d < size * 0.75 + 0.6 and pp.length() - position.length() < 0.8 + size * 0.5 and world.prey_ok:
				mad_hit = true
				mad_t = minf(mad_t, 0.35)
				world.struck.emit(float(dg[1]), mad_dir, self)
			if mad_t <= 0.0:
				mad = "cool"
				mad_t = 2.0
				spring = 0.0
		"cool":
			moving = move_toward(moving, 0.0, delta * 3.0)
			if mad_t <= 0.0:
				_calm_down(5.0 if mad_hit else 3.0)
	_gr = 0.0
	return mad != ""


func _calm_down(pause: float) -> void:
	if mad != "":
		world.mad_count = maxi(0, world.mad_count - 1)
	mad = ""
	spring = 0.0
	_calm_t = pause
	idle_mode = ""
	state = "idle"
	timer = 0.6
	target = home


func _exit_tree() -> void:
	if mad != "" and world != null and is_instance_valid(world):
		world.mad_count = maxi(0, world.mad_count - 1)


func _ground(delta: float, pp: Vector3) -> void:
	var went := false
	var to_player := pp - position
	var d := to_player.length()
	var fast := 1.0
	if tame == "follow" or tame == "call":
		# walks after you, stops a few steps away
		var keep := 2.2 + size * 0.8
		if d > keep + 1.0:
			target = pp - to_player.normalized() * keep
			state = "move"
			# (you whistled: it comes at a gallop and slows down close to you)
			fast = clampf((10.5 if d > 9.0 else (6.0 if d > 5.0 else 3.4)) / maxf(speed, 0.15), 1.2, 16.0)
			_dust_t -= delta
			if d > 7.0 and _dust_t <= 0.0 and swim_k < 0.3:
				_dust_t = 0.13
				Effects.dust(world, position, position.normalized(), Color(0.62, 0.55, 0.45), 0.35 + size * 0.5)
		elif state == "move":
			state = "idle"
			timer = 1.0
			if tame == "call":
				tame = "follow"
		if state == "idle":
			_face(to_player, delta)
			timer = maxf(timer, 0.5)
	elif tame == "stay":
		# tied / waiting: stays on the spot, looks around
		target = home
		if state == "move" and position.distance_to(home) < 0.5:
			state = "idle"
		timer = maxf(timer, 0.5)
		if d < 6.0:
			_face(to_player, delta * 0.5)
	if tame != "":
		pass
	elif temper == "danger" and _angry(delta, pp, to_player, d):
		return
	elif d < 22.0:
		_wary(delta, pp, to_player, d)
	if state == "flee":
		# (small ones scurry, big ones really run)
		fast = maxf(2.2, clampf(1.3 + size * 6.0, 1.4, 6.6) / maxf(speed, 0.15))
	var lift := 0.0
	match state:
		"idle":
			moving = move_toward(moving, 0.0, delta * 3.0)
			if hop > 0.0:      # finish the jump before resting
				hop += delta * 1.6
				if hop >= 1.0:
					hop = 0.0
			timer -= delta
			# calm grazers lie down and graze for a long time before they move on
			if timer <= 0.0 and bool(sp.get("lazy", false)) and idle_mode in ["rest", "graze"] and rng.randf() < 0.65:
				timer = rng.randf_range(5.0, 14.0)
			if timer <= 0.0:
				_pick_target(12.0)
		"move", "flee":
			var u := position.normalized()
			var dir := target - position
			dir -= u * dir.dot(u)
			if dir.length() < 0.4:
				state = "idle"
				timer = rng.randf_range(2.0, 5.0)
				if want_feed:
					# arrived at food or water: eat / drink for a while
					idle_mode = "graze"
					timer = rng.randf_range(5.0, 10.0)
					want_feed = false
				elif partner != null and is_instance_valid(partner):
					# met one of its own kind: they face each other for a moment
					idle_mode = "greet"
					timer = rng.randf_range(2.0, 4.5)
					_face(partner.position - position, 1.0)
					partner.state = "idle"
					partner.idle_mode = "greet"
					partner.timer = timer
					partner._face(position - partner.position, 1.0)
					partner = null
			else:
				var nxt := world.ground_point(position + dir.normalized() * speed * fast * delta)
				# (one look ahead for the next quarter of a metre)
				_way_t -= delta * speed * fast
				var free := true
				if _way_t <= 0.0:
					_way_t = 0.25
					free = _walkable(nxt) and (speed * fast < 0.5 or _walkable(position + dir.normalized() * 0.3))
				if not free:
					_way_t = 0.0
					state = "idle"
					timer = rng.randf_range(0.5, 1.5)
				else:
					if plan == "hopper":
						hop += delta * (1.6 if world.gravity > 5.0 else 0.8) * fast
						if hop >= 1.0:
							hop = 0.0
						if hop > 0.05:
							position = nxt
							went = true
					else:
						position = nxt
						went = true
					moving = move_toward(moving, 1.0, delta * 3.0)
					_face(dir, delta)
	var u2 := position.normalized()
	_gr_t -= delta
	if went:
		_gr = position.length()
		_gr_at = u2
	elif _gr_t <= 0.0 or _gr <= 0.0 or u2.distance_squared_to(_gr_at) > 1e-8:
		_gr_t = 0.4 + rng.randf() * 0.2
		_gr_at = u2
		_gr = world.ground_point(position).length()
	position = u2 * (_gr + lift)
	if bool(sp.get("amphibious", false)) or world.tide_on or water_lift > 0.01:
		# deep enough: it swims (in the monsoon flood everybody has to) - only the top of the back and the head (eyes, ears, nostrils
		# high up) stay above the water
		_swim_t -= delta
		if _swim_t <= 0.0:
			_swim_t = 0.06 if swim_k > 0.0 or water_lift > 0.01 else 0.3
			_swim_r = world.swim_surface(position)
		var sr := _swim_r
		var gr := _gr
		var want_lift := 0.0
		if sr > -INF and sr - gr > size * 0.42:
			want_lift = sr - gr - size * 0.36
		water_lift = lerpf(water_lift, want_lift, minf(1.0, delta * 3.0))
		swim_k = move_toward(swim_k, 1.0 if want_lift > 0.0 else 0.0, delta * 2.0)
		position += position.normalized() * water_lift
		if swim_k > 0.5 and moving < 0.2:
			idle_mode = "float"


func _float(delta: float, pp: Vector3) -> void:
	if _alt >= 0.0 and _come_flying(delta, pp):
		return
	var to_player := pp - position
	if to_player.length() < 10.0 and bool(sp.get("curious", false)):
		# drift towards the visitor and circle in front of it
		var b := SphereTerrain.surface_basis(pp.normalized(), 0.0)
		target = pp + (b.x * sin(t * 0.4) + b.z * cos(t * 0.4)) * 3.5
		state = "move"
	match state:
		"idle":
			timer -= delta
			if timer <= 0.0:
				_pick_target(14.0)
		"move":
			var u := position.normalized()
			var dir := target - position
			dir -= u * dir.dot(u)
			if dir.length() < 0.5:
				state = "idle"
				timer = rng.randf_range(2.0, 6.0)
			else:
				position += dir.normalized() * speed * delta
				_face(dir, delta)
	if _alt < 0.0:
		_alt = _high(99.0) * 0.7
	_alt = lerpf(_alt, _high(to_player.length()) * 0.7, minf(1.0, delta * 0.5))
	var lift := _alt + sin(t * 1.3) * 0.2
	var r := maxf(world.floor_radius(position), world.radius) + lift
	position = position.normalized() * r


## (Dec 24) Things that fly really fly: high over the land in wide circles, and higher still when
## you come close. Now and then they glide down for a moment - or you throw well.
var _alt := -1.0
var _swoop_t := 0.0

func _high(d: float) -> float:
	var h := 3.6 + fposmod(float(absi(hash(species_id)) % 997) * 0.618, 1.0) * 4.6 + size * 3.0
	if size < 0.09:
		h *= 0.55
	if _swoop_t > 0.0 and temper != "shy":
		h = 1.7 + size
	elif d < 13.0:
		h += lerpf(5.0, 0.0, clampf(d / 13.0, 0.0, 1.0)) * (0.5 if _notice() < 0.6 else 1.0)
	return h


func _come_flying(delta: float, pp: Vector3) -> bool:
	if tame == "":
		return false
	var goal := pp + (position - pp).normalized() * (2.0 + size) if tame != "stay" else home
	var u := position.normalized()
	var dir := goal - position
	dir -= u * dir.dot(u)
	var v := clampf(dir.length() * 1.6, 0.0, 11.0)
	if dir.length() > 0.3:
		position += dir.normalized() * v * delta
		_face(dir, delta * 2.0)
	moving = clampf(v / 3.0, 0.2, 1.0)
	_alt = lerpf(_alt, 0.35 + size * 0.25, minf(1.0, delta * 1.4))
	position = position.normalized() * (world.floor_radius(position) + _alt)
	return true


func _fly(delta: float, pp: Vector3) -> void:
	if _alt < 0.0:
		_alt = _high(99.0)
	if _come_flying(delta, pp):
		return
	var d := position.distance_to(pp)
	_swoop_t -= delta
	if _swoop_t < -14.0:
		_swoop_t = rng.randf_range(2.0, 4.5)
	# it keeps away from you: the whole circle moves off
	var hu := home.normalized()
	var off := home - pp
	off -= hu * off.dot(hu)
	if off.length() < 11.0 and temper != "calm":
		home = world.ground_point(home + (off.normalized() if off.length() > 0.1 else heading) * delta * 2.4 * _notice())
	var rr := fly_radius * 1.9
	fly_angle += (1.9 + speed * 1.5) / rr * delta
	var b := SphereTerrain.surface_basis(home.normalized(), 0.0)
	var p := home + (b.x * cos(fly_angle) + b.z * sin(fly_angle) * 0.7) * rr
	_alt = lerpf(_alt, _high(d), minf(1.0, delta * 0.8))
	p = p.normalized() * (world.floor_radius(p) + _alt + sin(t * 0.7) * 0.35)
	var dir := p - position
	position = p
	if dir.length() > 0.001:
		_face(dir, delta * 3.0)
	moving = 1.0


func _swim(delta: float) -> void:
	var wr := world.radius + world.water_level
	match state:
		"idle":
			timer -= delta
			if timer <= 0.0:
				for i in 12:
					var p := _near(home, rng.randf_range(4.0, 25.0))
					if world.terrain.height(p.normalized()) < world.water_level - 1.6:
						target = p
						state = "move"
						# a new depth too: some cruise near the surface, others near the seabed
						var floor_depth := world.water_level - world.terrain.height(p.normalized())
						var base := float(sp.get("depth", 0.45)) * SCALE * 2.0
						swim_goal = clampf(base + rng.randf_range(0.0, floor_depth * 0.8), 0.3, maxf(0.4, floor_depth - 0.5))
						break
				timer = 1.0
		"move":
			var u := position.normalized()
			var dir := target - position
			dir -= u * dir.dot(u)
			if dir.length() < 1.0:
				state = "idle"
				timer = rng.randf_range(1.0, 3.0)
			else:
				var nxt := position + dir.normalized() * speed * delta
				if world.terrain.height(nxt.normalized()) > world.water_level - 1.0:
					state = "idle"
				else:
					position = nxt
					_face(dir, delta)
	# sometimes leaps out of the water (with a splash going out and coming back in)
	# a swimmer close to you darts away (also under water)
	var pp := world.player_pos()
	if position.distance_to(pp) < 3.0 and state != "flee":
		target = position + (position - pp).normalized() * 8.0
		state = "move"
		swim_goal = clampf(swim_goal + rng.randf_range(-1.5, 1.5), 0.3, 12.0)
	swim_depth = lerpf(swim_depth, swim_goal, minf(1.0, delta * 0.5))
	var floor_now := world.water_level - world.terrain.height(position.normalized())
	var depth := clampf(swim_depth, 0.25, maxf(0.3, floor_now - 0.4))
	if leap < 0.0 and state == "move" and swim_depth < 1.0 and bool(sp.get("leaps", true)) and rng.randf() < delta * 0.08:
		leap = 0.0
		world.splash(position, clampf(size * SCALE * 2.5, 0.06, 1.2))
	# near the surface they ride the waves too
	var r := wr - depth + sin(t * 1.1) * 0.08 + world.wave_at(position) * clampf(1.0 - depth, 0.0, 1.0)
	if leap >= 0.0:
		leap += delta / 1.4
		if leap >= 1.0:
			leap = -1.0
			world.splash(position, clampf(size * SCALE * 3.5, 0.08, 1.6))
		else:
			r = wr - depth + sin(leap * PI) * (1.6 + depth)
	position = position.normalized() * r
	moving = 1.0


# ---------------------------------------------------------------- ecosystem
## Night animals sleep during the day (and day animals at night, if marked so)
## (Dec 26) ... but it wakes when you run past or come too close - or when it has to run
var _awake := 0.0
func _resting() -> bool:
	if _awake > 0.0:
		return false
	if bool(sp.get("night", false)):
		return world.daylight > 0.6 and loc != "burrow"
	return false


## Every half second: run from predators, follow the swarm leader, go to food
func _ecosystem(delta: float, pp: Vector3) -> void:
	if _awake > 0.0:
		_awake -= delta
	elif tame == "" and _resting():
		var gap := position.distance_to(pp) - size
		var v := world.player_speed()
		if state == "flee" or gap < 0.5 or (v > 1.7 and gap < 1.6) or (v > 4.6 and gap < 4.0):
			_awake = rng.randf_range(20.0, 35.0)
			idle_mode = ""
	if tame != "":
		return                  # (yours: no swarm, no fleeing from predators, no wandering off)
	check_t -= delta
	if leader and is_instance_valid(leader):
		var spot := leader.position + swarm_off.rotated(leader.position.normalized(), t * 0.3)
		# (calm grazers only follow when the group has moved on: they stay put to graze / rest)
		if not bool(sp.get("lazy", false)) or position.distance_to(spot) > maxf(size * 7.0, 2.5):
			target = spot
			if state != "flee":
				state = "move"
	if check_t > 0.0:
		return
	check_t = 0.5 + rng.randf() * 0.2
	if plan in ["walker", "hopper", "crawler", "tripod"] or (plan == "xeno" and loc in ["legs", "radial", "crawl"]):
		# a tsunami coming in, or standing in a flood: run for higher ground
		var low := world.terrain.height(position.normalized()) < world.water_level + 6.0
		var danger := world.water != null and world.water.tsunami_count() > 0 and low and world.water.tsunami_eta(position) < 35.0
		if world.flood and world.flood.busy() and world.flood.depth_at(position) > size * 0.3 and not bool(sp.get("amphibious", false)):
			danger = true
		if world.tide_on and state != "flee" and world.tide_r() > world.radius + world.terrain.height(position.normalized()) + size * 0.3:
			danger = true
		if danger and state != "flee":
			_flee_uphill()
			return
		# capybaras in a bad storm: they keep close together, or go into the water
		if bool(sp.get("amphibious", false)) and world.weather and float(world.weather.dark) > 0.6 and state == "idle" and rng.randf() < 0.15:
			if leader and is_instance_valid(leader):
				target = leader.position + swarm_off * 0.4
				state = "move"
				return
	# a noise nearby (running, a splash, a landing, a blast): bold ones come to look, shy ones
	# run, the rest stop and listen
	var nz: Array = world.last_noise
	if not nz.is_empty() and world.t - float(nz[1]) < 2.5 and float(nz[1]) > heard_t and state != "held":
		var np: Vector3 = nz[0]
		var nd := position.distance_to(np)
		if nd < float(nz[2]) * 14.0 and nd > 1.5:
			heard_t = float(nz[1])
			if bold > 0.62 and plan in ["walker", "hopper", "crawler", "tripod", "xeno"]:
				target = world.ground_point(np + (position - np).normalized() * (2.0 + rng.randf() * 2.0))
				state = "move"
				idle_mode = ""
				return
			elif bold < 0.35 or nd < float(nz[2]) * 4.0:
				target = world.ground_point(position + (position - np).normalized() * 10.0)
				state = "flee"
				return
			else:
				state = "idle"
				timer = rng.randf_range(1.0, 2.5)
				idle_mode = "look"
				_face(np - position, 1.0)
				return
	# now and then it goes over to another of its kind (groups stay together, they greet)
	if state == "idle" and partner == null and rng.randf() < 0.1 and plan in ["walker", "hopper", "crawler", "tripod", "xeno"]:
		for a: Wildlife in world.animals:
			if a != self and a.species_id == species_id and a.visible and not a.held and position.distance_squared_to(a.position) < 49.0 \
					and position.distance_squared_to(a.position) > 1.0:
				partner = a
				target = a.position + (position - a.position).normalized() * maxf(size * 4.0, 0.25)
				state = "move"
				break
	# small animals keep away from hunters
	if size < 0.9 * SCALE and not bool(sp.get("predator", false)):
		for a: Wildlife in world.animals:
			if a != self and bool(a.sp.get("predator", false)) and a.visible and position.distance_squared_to(a.position) < 81.0:
				var away := position + (position - a.position).normalized() * 10.0
				target = world.ground_point(away)
				state = "flee"
				return
	# predators stalk the nearest small animal now and then
	if bool(sp.get("predator", false)) and state == "idle" and rng.randf() < 0.3:
		for a: Wildlife in world.animals:
			if a != self and a.size < 0.9 * SCALE and not a.held and a.visible and position.distance_squared_to(a.position) < 400.0:
				target = a.position
				state = "move"
				return


## Runs to the highest ground nearby (from a tsunami / a flood)
func _flee_uphill() -> void:
	var best := position
	var best_h := world.terrain.height(position.normalized())
	for i in 10:
		var p := _near(position, rng.randf_range(8.0, 18.0))
		var hp := world.terrain.height(p.normalized())
		if hp > best_h and world.terrain.slope(p) < 0.45:
			best_h = hp
			best = p
	target = best
	state = "flee"
	idle_mode = ""


## In flood water: the current carries it along (amphibians swim with it)
func _in_flood(delta: float) -> void:
	var fd := world.flood.depth_at(position)
	if fd < 0.03:
		return
	var fl := world.flood.flow_at(position)
	var k := clampf(fd / maxf(size, 0.1), 0.1, 1.0) * (0.6 if bool(sp.get("amphibious", false)) else 0.9)
	position = world.ground_point(position + fl * delta * k)
	if bool(sp.get("amphibious", false)) or fd > size * 0.5:
		var lift := maxf(0.0, fd - size * 0.36)
		position += position.normalized() * lift
		if not bool(sp.get("amphibious", false)):
			bob.rotation.z = sin(t * 3.1) * 0.25          # (struggling in the water)


## A sea animal on land: it flops and slides back towards the nearest water
func _stranded(delta: float) -> void:
	timer -= delta
	if timer <= 0.0 or state != "stranded":
		state = "stranded"
		timer = 1.0
		var best := position
		var best_h := INF
		for i in 12:
			var p := _near(position, 3.0)
			var h := world.terrain.height(p.normalized())
			if h < best_h:
				best_h = h
				best = p
		target = best
	var u := position.normalized()
	var dir := target - position
	dir -= u * dir.dot(u)
	# little flops: short hops forward
	var hop_k := absf(sin(t * 5.0))
	var step := dir.normalized() * 0.35 * delta * (0.4 + hop_k) if dir.length() > 0.05 else Vector3.ZERO
	if dir.length() > 0.05:
		_face(dir, delta)
	# re-project onto the ground every frame (no drifting up), plus a small flop
	position = world.ground_point(position + step) + u * hop_k * 0.03
	moving = 0.6


## Burrowers: come up to feed, dig back down (also when you come too close)
func _burrow(delta: float, pp: Vector3) -> void:
	burrow_t -= delta
	var want_down := burrow_t < 0.0
	if not bool(sp.get("curious", false)) and position.distance_to(pp) < 5.0:
		want_down = true
		burrow_t = minf(burrow_t, -3.0)
	if bool(sp.get("night", false)) and world.daylight > 0.6:
		want_down = true
	if burrow_t < -rng.randf_range(5.0, 9.0):
		burrow_t = rng.randf_range(6.0, 12.0)
	var was := submerged
	submerged = move_toward(submerged, 1.0 if want_down else 0.0, delta * 1.5)
	if (was < 0.5 and submerged >= 0.5) or (was > 0.5 and submerged <= 0.5):
		Effects.dust(world, position, position.normalized(), Color(0.45, 0.4, 0.35), 0.6)
	_ground(delta, pp)
	bob.position.y = -submerged * size * 1.3
	if head:
		head.rotation.x = sin(t * 0.9) * 0.3 * (1.0 - submerged)


## Climbers: crawl up and down big trees, spires and ice walls
func _climb(delta: float, pp: Vector3) -> void:
	if climb_r <= 0.0:
		var best := 1e9
		for o: Array in world.obstacles:
			var c: Vector3 = o[0]
			var rr := float(o[1])
			var d := c.distance_squared_to(home)
			if rr >= 1.0 and d < best and d < 900.0:
				best = d
				climb_c = world.ground_point(c)
				climb_r = minf(rr, 2.5)
		if climb_r <= 0.0:
			climb_r = -1.0
	if climb_r < 0.0:
		_ground(delta, pp)
		return
	var u := climb_c.normalized()
	timer -= delta
	if timer <= 0.0:
		climb_goal = rng.randf_range(0.6, 9.0)
		timer = rng.randf_range(3.0, 7.0)
		climb_a += rng.randf_range(-1.0, 1.0)
	if position.distance_to(pp) < 4.0 and not bool(sp.get("curious", false)):
		climb_goal = 10.0                      # climbs up out of reach
	var dh := climb_goal - climb_h
	climb_h += clampf(dh, -speed * delta, speed * delta)
	moving = clampf(absf(dh), 0.0, 1.0)
	var b := SphereTerrain.surface_basis(u, climb_a)
	var out := b.x
	position = climb_c + u * climb_h + out * (climb_r + 0.15)
	# body against the trunk: belly towards it, head up (or down when climbing down)
	var fwd := u if dh >= 0.0 else -u
	basis = Basis(fwd.cross(out).normalized(), out, fwd)
	custom_basis = true


## Rooted organisms: open their feeding crown, close it when something comes close
func _sessile(delta: float, pp: Vector3) -> void:
	moving = 0.0
	_gr_t -= delta
	if _gr_t <= 0.0:
		_gr_t = 1.0
		position = world.ground_point(home)
	shy_k = move_toward(shy_k, 1.0 if position.distance_squared_to(pp) < 12.0 else 0.0, delta * 1.4)
	var core: Node3D = get_meta("core") if has_meta("core") else null
	if core:
		var shy := position.distance_to(pp) < 3.5
		var want := 0.45 if shy else 1.0 + sin(t * 0.8) * 0.05
		core.scale = core.scale.lerp(Vector3.ONE * want, minf(1.0, delta * 3.0))


func _animate(delta: float) -> void:
	if fauna != null:
		_animate_fauna(delta)
		return
	var walk := t * speed * 7.0
	for l: Array in legs:
		var pv: Node3D = l[0]
		pv.rotation.x = sin(walk + float(l[1])) * 0.55 * moving
	match plan:
		"walker":
			# standing still: look around, graze or rest (picked anew every time it stops)
			if moving < 0.1 and idle_mode == "":
				idle_mode = ["look", "graze", "rest"][rng.randi() % 3]
			elif moving > 0.5:
				idle_mode = ""
			var still := 1.0 - moving
			var rest := 0.08 * size * still if idle_mode == "rest" else 0.0
			bob.position.y = absf(sin(walk)) * 0.04 * size * moving + sin(t * 2.0) * 0.012 * size - rest
			bob.scale = Vector3(1.0, 1.0 + sin(t * 2.2) * 0.02, 1.0 + sin(t * 2.2) * 0.012)     # breathing
			if head:
				match idle_mode:
					"graze":
						head.rotation.x = lerpf(head.rotation.x, (0.6 + sin(t * 7.0) * 0.06) * still, minf(1.0, delta * 3.0))
						head.rotation.y = sin(t * 0.4) * 0.15 * still
					"look":
						head.rotation.x = lerpf(head.rotation.x, sin(t * 0.8) * 0.12 * still, minf(1.0, delta * 3.0))
						head.rotation.y = sin(t * 0.9) * 0.6 * still
					_:
						head.rotation.x = lerpf(head.rotation.x, 0.1 * still, minf(1.0, delta * 3.0))
						head.rotation.y = sin(t * 0.3) * 0.1 * still
			if tail:
				tail.rotation.y = sin(t * 2.5) * 0.4
		"hopper":
			var h := sin(hop * PI) * (1.6 if world.gravity < 5.0 else 0.6) * size * 1.4 if hop > 0.0 else 0.0
			bob.position.y = h
			var squash := 1.0 + (0.12 * sin(t * 3.0) if hop == 0.0 else -0.1 * sin(hop * PI))
			bob.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))
			for e: Node3D in ears:
				e.rotation.x = sin(t * 4.0 + e.position.x) * 0.15 - hop * 0.4
		"floater":
			for td: Array in tendrils:
				var pv: Node3D = td[0]
				pv.rotation = Vector3(sin(t * 1.7 + float(td[1]) * 2.0) * 0.35, 0, cos(t * 1.4 + float(td[1])) * 0.3)
			bob.rotation.y += delta * 0.3
		"flyer":
			for w: Array in wings:
				var pv: Node3D = w[0]
				pv.rotation.z = sin(t * 14.0) * 0.8 * float(w[1])
			bob.rotation.z = sin(fly_angle) * 0.25
		"swimmer":
			for w: Array in wings:
				var pv: Node3D = w[0]
				pv.rotation.z = sin(t * 2.4) * 0.35 * float(w[1])
			bob.rotation.x = -cos(leap * PI) * 0.6 if leap >= 0.0 else 0.0
		"crawler":
			# the body ripples like a wave from head to tail
			for i in segs.size():
				var sg: Node3D = segs[i]
				sg.position.x = sin(t * speed * 6.0 - i * 0.9) * 0.07 * size * (0.3 + moving)
				sg.position.y = float(sg.get_meta("y0", 0.0)) + absf(sin(t * speed * 6.0 - i * 0.9)) * 0.02 * size * moving
			if head:
				head.rotation.y = sin(t * 1.3) * 0.4 * (1.0 - moving)
		"gasbag":
			var pulse := 1.0 + sin(t * 1.4) * 0.06
			bob.scale = Vector3(pulse, 1.0 / pulse, pulse)
			for td: Array in tendrils:
				var pv: Node3D = td[0]
				pv.rotation = Vector3(sin(t * 1.1 + float(td[1]) * 2.0) * 0.3, 0, cos(t * 0.9 + float(td[1])) * 0.25)
			for w: Array in wings:
				var pv: Node3D = w[0]
				pv.rotation.z = sin(t * 1.8) * 0.35 * float(w[1])
			bob.rotation.y += delta * 0.15
		"tripod":
			bob.position.y = sin(walk * 0.5) * 0.08 * size * moving + sin(t * 1.6) * 0.03 * size
			bob.rotation.y = sin(t * 0.4) * 0.3 * (1.0 - moving)
			if head:
				head.rotation.x = sin(t * 0.7) * 0.25
		"skimmer":
			for w: Array in wings:
				var pv: Node3D = w[0]
				var ph := float(w[2]) if w.size() > 2 else 0.0
				pv.rotation.z = sin(t * 11.0 + ph) * 0.7 * float(w[1])
			bob.rotation.z = sin(fly_angle) * 0.3
			if tail:
				tail.rotation.y = sin(t * 3.0) * 0.4
		"jelly":
			var p2 := 1.0 + sin(t * 2.2) * 0.12
			bob.scale = Vector3(p2, 1.0 / p2, p2)
			for td: Array in tendrils:
				var pv: Node3D = td[0]
				pv.rotation = Vector3(sin(t * 1.5 + float(td[1]) * 2.0) * 0.4, 0, cos(t * 1.2 + float(td[1])) * 0.35)
	if plan == "xeno":
		_animate_xeno(delta)
	if sp.has("model"):
		_animate_model(delta)
	# glowing organs breathe (at night they glow brighter and flash together as a signal)
	var night := 1.0 - world.daylight
	for o: Array in organs:
		var om: MeshInstance3D = o[0]
		var signal_flash := 0.0
		if night > 0.5 and bool(sp.get("signals", false)):
			signal_flash = maxf(0.0, sin(world.t * 2.0 + float(hash(species_id) % 7))) * 0.6
		om.scale = Vector3.ONE * float(o[1]) * (1.0 + sin(t * 2.6 + float(o[2])) * 0.15 + signal_flash)


## The sculpted animals: the bones move by the model's own list (Fauna.animate), the whole body
## bobs, hops, breathes and banks here
func _animate_fauna(delta: float) -> void:
	var p := position
	if _last_p != Vector3.ZERO and delta > 0.0:
		_pace = lerpf(_pace, minf(p.distance_to(_last_p) / delta, 9.0) if not held else 0.8, minf(1.0, delta * 8.0))
	_last_p = p
	if plan in ["walker", "xeno", "tripod", "crawler"] or (plan == "hopper" and hop == 0.0):
		if moving < 0.1 and idle_mode == "":
			idle_mode = ["look", "graze", "rest"][rng.randi() % 3]
		elif moving > 0.5:
			idle_mode = ""
	Fauna.animate(self, delta)
	var m := fauna.meta
	var y := 0.0
	var pitch := 0.0
	var roll := 0.0
	var scl := Vector3.ONE
	var breath := sin(t * 2.0 + float(get_instance_id() % 7))
	var how := plan if plan != "xeno" else loc
	match how:
		"walker", "tripod", "legs", "radial", "crawl", "crawler", "burrow", "climb":
			# the body sinks when the legs are spread and rises over the standing leg
			var lg := float(m.get("leg", 0.0))
			y = -lg * 0.09 * (1.0 - cos(gait_t * 2.0)) * 0.5 * moving
			y -= float(m.get("sit" if sits else "lie", 0.0)) * rest_k
			roll = sin(gait_t) * float(m.get("sway", 0.02)) * moving
			scl = Vector3(1.0 + breath * 0.008, 1.0 + breath * 0.010, 1.0)
			if swim_k > 0.0:
				pitch = -0.06 * swim_k
		"hopper":
			var g := world.gravity if world != null else 9.0
			var k := sin(hop * PI) if hop > 0.0 else 0.0
			y = k * (1.6 if g < 5.0 else 0.6) * size * 1.4
			pitch = -cos(hop * PI) * 0.38 if hop > 0.0 else 0.0
			var sq := 1.0 + (0.018 * breath if hop == 0.0 else -0.05 * cos(hop * TAU))
			scl = Vector3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq))
		"floater", "gasbag", "jelly", "hover":
			var pu := 1.0 + sin(t * (2.2 if how == "jelly" else 1.4)) * float(m.get("pulse", 0.07))
			scl = Vector3(pu, 1.0 / pu, pu)
			bob.rotation.y += delta * float(m.get("spin", 0.12))
		"flyer", "skimmer", "wing":
			roll = sin(fly_angle) * 0.28
			y = sin(t * float(m.get("flap", 8.0)) + 1.5) * size * 0.035
		"swimmer", "swim":
			pitch = -cos(leap * PI) * 0.6 if leap >= 0.0 else 0.0
		"sessile":
			# (it ducks when you come close)
			scl = Vector3(1.0 - breath * 0.012 - shy_k * 0.12, 1.0 + breath * 0.02 - shy_k * 0.38, 1.0 - breath * 0.012 - shy_k * 0.12)
	bob.position.y = y
	bob.scale = scl
	bob.rotation.x = pitch
	bob.rotation.z = roll
	if rear_k > 0.0 or spring > 0.0 or mad == "go":
		# (rears up and shakes; a pounce flies through the air; a charge keeps its head low)
		var bear := species_id in ["moss_bear", "sail_elephant", "drift_hulk", "rockhorn_goat", "basalt_ram"]
		bob.rotation.x += -rear_k * (0.42 if bear else 0.10) + (0.10 if mad == "go" and spring <= 0.0 else 0.0) - spring * 0.25
		bob.rotation.z += sin(t * 27.0) * 0.022 * rear_k
		bob.position.y += spring + rear_k * size * (0.10 if bear else -0.05)
	if fauna.fur != null and _fur_mi == null:
		_fur_mi = skel.get_node_or_null("fur") as MeshInstance3D


var _fur_mi: MeshInstance3D = null


func _animate_xeno(delta: float) -> void:
	var walk := t * speed * 7.0
	var core: Node3D = get_meta("core") if has_meta("core") else null
	# segmented bodies ripple from head to tail
	for i in segs.size():
		var sg: Node3D = segs[i]
		sg.position.x = sin(t * speed * 6.0 - i * 0.9) * 0.07 * size * (0.3 + moving)
	# knees bend with the step
	for k in get_meta("knees", []):
		var kn: Node3D = k
		kn.rotation.z = sin(walk + kn.get_index()) * 0.25 * moving
	# breathing
	if core and loc != "sessile":
		var br := 1.0 + sin(t * 1.9) * 0.025
		core.scale = Vector3(br, 1.0 / br, br)
		if loc in ["legs", "radial"]:
			core.position.y = float(core.get_meta("h0", core.position.y)) + absf(sin(walk)) * 0.03 * size * moving
	for w: Array in wings:
		var pv: Node3D = w[0]
		var sx := float(w[1])
		if sx == 0.0:
			# membranes, sails and skirts ripple
			pv.rotation.x = sin(t * float(w[2]) * 0.4) * 0.12
			pv.scale.x = 1.0 + sin(t * float(w[2]) * 0.5) * 0.05
		elif loc == "wing":
			pv.rotation.z = sin(t * 9.0 + float(w[2])) * 0.75 * sx
		elif loc == "swim":
			pv.rotation.z = sin(t * 2.8 - float(w[2])) * 0.35 * sx
		else:
			pv.rotation.y = sin(t * float(w[2]) + 0.5) * 0.25 * sx          # fans, mandibles
	for td: Array in tendrils:
		var p: Node3D = td[0]
		p.rotation = Vector3(sin(t * 1.5 + float(td[1]) * 2.0) * 0.35, 0, cos(t * 1.2 + float(td[1])) * 0.3)
	if loc == "swim" and str(genes.get("fin", "")) == "jets":
		var pulse := 1.0 + sin(t * 2.4) * 0.14
		bob.scale = Vector3(pulse, 1.0 / pulse, pulse)
	# eyes blink now and then and look around
	blink_t -= delta
	for e in eyes:
		var ey: Node3D = e
		ey.scale.y = 0.15 if blink_t < 0.12 and blink_t > 0.0 else 1.0
		ey.rotation.y = sin(t * 0.7 + ey.get_index()) * 0.3
	if blink_t < 0.0:
		blink_t = rng.randf_range(2.0, 6.0)
	# feeding: the mouth works while grazing
	var mouth: Node3D = get_meta("mouth") if has_meta("mouth") else null
	if mouth:
		mouth.rotation.x = (sin(t * 6.0) * 0.25) if idle_mode == "graze" and moving < 0.3 else 0.0
	if head and idle_mode == "graze" and moving < 0.3:
		head.rotation.x = lerpf(head.rotation.x, 0.45, minf(1.0, delta * 3.0))
	elif head:
		head.rotation.x = lerpf(head.rotation.x, sin(t * 0.6) * 0.1, minf(1.0, delta * 3.0))
		head.rotation.y = sin(t * 0.5) * 0.3 * (1.0 - moving)
	if moving < 0.1 and idle_mode == "":
		idle_mode = ["look", "graze", "rest"][rng.randi() % 3]
	elif moving > 0.5:
		idle_mode = ""


# ================================================================== fable beasts
## Terrestrial-looking animals (fox, deer, lion, bear, goat ...) with one or two strange,
## fable-like features that fit their planet: crystal antlers, a mane of leaves, mushrooms on
## the back, a tail of embers, glowing stripes. Built from the species' "beast" recipe:
##   len / girth / leg / neck / head / snout   body proportions (times the size)
##   ears: pointy | round | long | tufted      tail: brush | thin | stub | fan | flame
##   horns: none | antlers | ram | unicorn | crystal | coral | twin
##   back: none | spikes | moss | mushrooms | crystals | plates | shag
##   mane: a colour (fur of that colour around the neck) or "leaves"
##   marks: glowing stripes ("glow" colour), eye_glow, tusks, feet: hoof | paw
func _build_beast(col: Color, acc: Color, s: float) -> void:
	var b: Dictionary = sp.get("beast", {})
	var L := float(b.get("leg", 0.26)) * s
	var g := float(b.get("girth", 0.15)) * s
	var bl := float(b.get("len", 0.32)) * s
	var fur := _fur_mat(col)
	var fur2 := _fur_mat(acc)
	var glow_c := Color(b.get("glow", acc))
	var glow := WorldProps.std(glow_c, 0.3, 0.0, glow_c, 2.6)
	var horn_c := Color(b.get("horn", "#e6dcc4"))
	var horn := _plain_mat("beast_horn_" + horn_c.to_html(false), horn_c, 0.45)
	if bool(b.get("horn_glow", false)):
		horn = WorldProps.std(horn_c, 0.15, 0.2, horn_c, 1.8)
	var dark := _plain_mat("beast_dark", Color("#1e1a18"), 0.5)
	var by := L + g * 0.75
	# ---- body: chest, belly and rump melt into one shape
	_ell(bob, fur, Vector3(0, by, 0), Vector3(g, g * 0.95, bl), Vector3.ZERO, 18)
	_ell(bob, fur, Vector3(0, by + g * 0.08, bl * 0.5), Vector3(g * 1.06, g * 1.08, bl * 0.55), Vector3(0.1, 0, 0), 16)
	_ell(bob, fur, Vector3(0, by + g * 0.05, -bl * 0.55), Vector3(g * 1.0, g * 1.0, bl * 0.5), Vector3.ZERO, 16)
	# ---- legs: upper and lower part, hooves or paws
	var hoof := str(b.get("feet", "paw")) == "hoof"
	for i in 2:
		for sx: float in [-1.0, 1.0]:
			var front := i == 0
			var pv := Node3D.new()
			var hy := by - g * 0.35
			pv.position = Vector3(sx * g * 0.58, hy, bl * (0.62 if front else -0.6))
			bob.add_child(pv)
			var knee := Vector3(0, -hy * 0.5, (-0.04 if front else 0.05) * s)
			var foot := Vector3(0, -hy + s * 0.025, 0)
			_seg(pv, fur, Vector3(0, g * 0.25, 0), knee, g * (0.42 if front else 0.5), g * 0.22, 10)
			_seg(pv, fur, knee, foot, g * 0.22, g * 0.15, 8)
			if hoof:
				_seg(pv, dark, foot + Vector3(0, s * 0.03, 0), foot - Vector3(0, s * 0.02, 0), g * 0.16, g * 0.19, 8)
			else:
				_ell(pv, fur, foot + Vector3(0, 0, g * 0.08), Vector3(g * 0.2, g * 0.13, g * 0.26), Vector3.ZERO, 10)
			legs.append([pv, i * PI + (0.0 if sx < 0.0 else PI)])
	# ---- neck and head
	var nk := float(b.get("neck", 0.45))
	var nl := float(b.get("neck_len", 0.2)) * s
	var base := Vector3(0, by + g * 0.25, bl * 0.85)
	var top := base + Vector3(0, nk, 1.0 - nk * 0.6).normalized() * nl
	_seg(bob, fur, base, top, g * 0.62, g * 0.42, 12)
	var hr := float(b.get("head", 0.095)) * s
	head = Node3D.new()
	head.position = top
	bob.add_child(head)
	_ell(head, fur, Vector3(0, 0, 0), Vector3(hr, hr * 0.92, hr * 1.1), Vector3.ZERO, 16)
	var sn := float(b.get("snout", 0.1)) * s
	_seg(head, fur, Vector3(0, -hr * 0.12, hr * 0.5), Vector3(0, -hr * 0.3, hr * 0.6 + sn), hr * 0.62, hr * 0.38, 12)
	_ell(head, dark, Vector3(0, -hr * 0.24, hr * 0.62 + sn), Vector3(hr * 0.24, hr * 0.17, hr * 0.12), Vector3.ZERO, 10)
	var eg: Color = Color(b.get("eye_glow", "#00000000"))
	for sx: float in [-1.0, 1.0]:
		_eye1(head, Vector3(sx * hr * 0.62, hr * 0.28, hr * 0.62), hr * 0.17, eg)
	if bool(b.get("tusks", false)):
		for sx: float in [-1.0, 1.0]:
			_tube(head, horn, Vector3(sx * hr * 0.35, -hr * 0.45, hr * 0.5 + sn * 0.7), Vector3(sx * hr * 0.55, hr * 0.15, hr * 0.7 + sn), Vector3(sx * hr * 0.2, -hr * 0.2, 0), hr * 0.12, hr * 0.03, 6)
	# ---- ears
	var et := str(b.get("ears", "pointy"))
	for sx: float in [-1.0, 1.0]:
		var ep := Node3D.new()
		ep.position = Vector3(sx * hr * 0.55, hr * 0.7, -hr * 0.25)
		head.add_child(ep)
		ears.append(ep)
		match et:
			"round":
				_ell(ep, fur, Vector3(sx * hr * 0.05, hr * 0.15, 0), Vector3(hr * 0.3, hr * 0.3, hr * 0.1), Vector3(0, sx * 0.3, 0), 10)
			"long":
				_seg(ep, fur, Vector3.ZERO, Vector3(sx * hr * 0.35, hr * 1.7, -hr * 0.5), hr * 0.24, hr * 0.12, 8)
			"tufted":
				_seg(ep, fur, Vector3.ZERO, Vector3(sx * hr * 0.25, hr * 0.85, -hr * 0.1), hr * 0.27, hr * 0.04, 6)
				_seg(ep, fur2, Vector3(sx * hr * 0.25, hr * 0.8, -hr * 0.1), Vector3(sx * hr * 0.3, hr * 1.25, -hr * 0.12), hr * 0.05, hr * 0.01, 5)
			_:
				_seg(ep, fur, Vector3.ZERO, Vector3(sx * hr * 0.25, hr * 0.85, -hr * 0.1), hr * 0.27, hr * 0.03, 6)
	# ---- horns / antlers
	var ht := str(b.get("horns", "none"))
	var hm: Material = glow if ht in ["crystal", "coral"] else horn
	for sx: float in [-1.0, 1.0]:
		var hb := Vector3(sx * hr * 0.35, hr * 0.8, hr * 0.05)
		match ht:
			"antlers", "coral":
				var tip := hb + Vector3(sx * hr * 1.1, hr * 2.4, -hr * 0.9)
				_tube(head, hm, hb, tip, Vector3(sx * hr * 0.5, 0, hr * 0.3), hr * 0.13, hr * 0.05, 6)
				for k in 3:
					var f := 0.35 + k * 0.22
					var at := hb.lerp(tip, f) + Vector3(sx * hr * 0.15, 0, 0)
					_seg(head, hm, at, at + Vector3(sx * hr * 0.2, hr * (0.8 - k * 0.15), hr * (0.5 if k % 2 == 0 else -0.2)), hr * 0.07, hr * 0.025, 5)
			"ram":
				var prev := hb
				for k in 7:
					var a := k * 0.75
					var nxt := hb + Vector3(sx * (hr * 0.35 + k * hr * 0.12), hr * 0.45 * sin(a), -hr * 0.55 * (1.0 - cos(a)) + hr * 0.15 * k * 0.2)
					_seg(head, hm, prev, nxt, hr * (0.24 - k * 0.025), hr * (0.22 - k * 0.025), 7)
					prev = nxt
			"twin":
				_tube(head, hm, hb, hb + Vector3(sx * hr * 0.4, hr * 1.4, -hr * 0.7), Vector3(0, 0, hr * 0.4), hr * 0.12, hr * 0.02, 6)
			"crystal":
				for k in 3:
					var cb := hb + Vector3(sx * hr * 0.1 * k, 0, -hr * 0.25 * k)
					_seg(head, hm, cb, cb + Vector3(sx * hr * (0.3 + 0.2 * k), hr * (1.6 - 0.35 * k), -hr * 0.3), hr * 0.16, hr * 0.01, 4)
	if ht == "unicorn":
		_seg(head, glow, Vector3(0, hr * 0.75, hr * 0.45), Vector3(0, hr * 2.4, hr * 1.2), hr * 0.13, hr * 0.01, 6)
	# ---- mane: fur of another colour, or leaves, around neck and head
	var mane := str(b.get("mane", ""))
	if mane != "":
		var mm: Material = fur2
		if mane == "leaves":
			mm = _plain_mat("beast_leaf", Color("#3f8a2e"), 0.6)
		for k in 9:
			var a := (k / 8.0 - 0.5) * PI * 1.5
			var mp := top + Vector3(sin(a) * hr * 1.15, cos(a) * hr * 0.9 + hr * 0.2, -hr * 0.55)
			if mane == "leaves":
				_ell(bob, mm, mp, Vector3(hr * 0.42, hr * 0.12, hr * 0.7), Vector3(-0.6, 0, a), 8)
			else:
				_ell(bob, mm, mp, Vector3(hr * 0.55, hr * 0.55, hr * 0.6), Vector3.ZERO, 10)
		_ell(bob, mm, base.lerp(top, 0.4) + Vector3(0, g * 0.25, -g * 0.1), Vector3(g * 0.78, g * 0.8, g * 0.7), Vector3.ZERO, 12)
	# ---- the back
	match str(b.get("back", "none")):
		"spikes", "crystals", "plates":
			var bk := str(b.get("back", ""))
			var bm: Material = glow if bk == "crystals" else horn
			for k in 6:
				var z := bl * (0.7 - k * 0.27)
				var ph := Vector3(0, by + g * 0.9, z)
				if bk == "plates":
					_ell(bob, bm, ph + Vector3(0, g * 0.25, 0), Vector3(g * 0.08, g * 0.45, g * 0.4), Vector3.ZERO, 6)
				else:
					_seg(bob, bm, ph, ph + Vector3(rng.randf_range(-0.2, 0.2) * g, g * (0.7 + 0.25 * sin(k * 1.7)), -g * 0.2), g * 0.2, g * 0.015, 4 if bk == "crystals" else 5)
		"moss":
			var moss := _plain_mat("beast_moss", Color("#4e7a2c"), 0.95)
			for k in 7:
				var z := bl * rng.randf_range(-0.9, 0.9)
				_ell(bob, moss, Vector3(rng.randf_range(-0.4, 0.4) * g, by + g * 0.82, z), Vector3(g * 0.45, g * 0.2, g * 0.5), Vector3.ZERO, 8)
		"mushrooms":
			var stem := _plain_mat("beast_stem", Color("#e8e0d0"), 0.7)
			for k in 5:
				var p := Vector3(rng.randf_range(-0.45, 0.45) * g, by + g * 0.85, bl * rng.randf_range(-0.8, 0.7))
				var hgt := g * rng.randf_range(0.35, 0.8)
				_seg(bob, stem, p, p + Vector3(0, hgt, 0), g * 0.07, g * 0.06, 6)
				_ell(bob, glow, p + Vector3(0, hgt, 0), Vector3(g * 0.3, g * 0.13, g * 0.3), Vector3.ZERO, 10)
		"shag":
			for k in 10:
				var a := (k % 5) / 4.0 * 2.0 - 1.0
				var sx2 := -1.0 if k < 5 else 1.0
				_ell(bob, fur, Vector3(sx2 * g * 0.85, by - g * 0.55, a * bl * 0.8), Vector3(g * 0.22, g * 0.6, g * 0.3), Vector3(0, 0, sx2 * 0.15), 8)
	# ---- glowing stripes across the flanks
	var marks := int(b.get("marks", 0))
	for k in marks:
		var z := bl * (0.75 - 1.5 * k / maxf(1.0, marks - 1.0))
		for sx: float in [-1.0, 1.0]:
			_ell(bob, glow, Vector3(sx * g * 0.93, by + g * 0.2, z), Vector3(g * 0.08, g * 0.55, g * 0.12), Vector3(0.35, 0, sx * 0.25), 6)
	# ---- tail
	tail = Node3D.new()
	tail.position = Vector3(0, by + g * 0.35, -bl * 1.02)
	bob.add_child(tail)
	match str(b.get("tail", "thin")):
		"brush":
			_ell(tail, fur, Vector3(0, -g * 0.1, -bl * 0.55), Vector3(g * 0.42, g * 0.42, bl * 0.6), Vector3(0.5, 0, 0), 12)
			_ell(tail, fur2, Vector3(0, -g * 0.45, -bl * 1.05), Vector3(g * 0.3, g * 0.3, bl * 0.2), Vector3(0.5, 0, 0), 10)
		"stub":
			_ell(tail, fur, Vector3(0, 0, -g * 0.15), Vector3(g * 0.25, g * 0.22, g * 0.25), Vector3.ZERO, 8)
		"fan":
			for k in 7:
				var a := (k / 6.0 - 0.5) * 1.8
				_ell(tail, fur2, Vector3(sin(a) * g * 0.8, cos(a) * g * 0.8, -g * 0.3), Vector3(g * 0.2, g * 0.7, g * 0.05), Vector3(0, 0, -a), 8)
		"flame":
			for k in 4:
				_seg(tail, glow, Vector3(0, 0, -k * g * 0.3), Vector3(rng.randf_range(-0.3, 0.3) * g, g * (0.6 - k * 0.1), -k * g * 0.3 - g * 0.5), g * (0.28 - k * 0.04), g * 0.01, 6)
		_:
			_tube(tail, fur, Vector3.ZERO, Vector3(0, -L * 0.7, -bl * 0.6), Vector3(0, -L * 0.1, -bl * 0.2), g * 0.12, g * 0.07, 6)
			_ell(tail, fur2, Vector3(0, -L * 0.72, -bl * 0.62), Vector3(g * 0.16, g * 0.3, g * 0.16), Vector3.ZERO, 8)
