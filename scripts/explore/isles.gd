class_name Isles
extends Node3D
## (Dec 23) Sky gardens: chains of floating islands. Each island is solid ground - soil and rock,
## a meadow with flowers on top, roots hanging out of the bottom. You jump from one to the next
## up to the big one, walk THROUGH under them, bump your head against them, and can't walk into
## their sides. The big island loses a fall (water, glowing spores, sand, lava ...) over its
## edge and carries a sky crystal: the reward for climbing up.
##
## Everything that walks asks the same shape that is drawn (RockKit.Isle), so there are no
## invisible walls and no holes.

signal crystal_taken(at: Vector3, id: String)

## [gardens, rock colour, soil colour, colour of the fall, its glow, what grows on the big island, hanging glow]
const KIND := {
	"pebble": [3, Color("#8a7d70"), Color("#6f5c48"), Color(0.75, 0.68, 0.6, 0.6), 0.0, "boulder", Color.BLACK],
	"glacia": [4, Color("#8fa3b4"), Color("#6f7f8c"), Color(0.8, 0.93, 1.0, 0.8), 0.15, "crystal_field", Color("#7fe0ff")],
	"mycelia": [5, Color("#5f5266"), Color("#4c3a4a"), Color(0.45, 1.0, 0.88, 0.75), 1.1, "tiered_cap", Color("#58f0dc")],
	"aquora": [4, Color("#8d8578"), Color("#6b5338"), Color(0.84, 0.95, 1.0, 0.85), 0.0, "palm_tree", Color.BLACK],
	"verdis": [5, Color("#6f675a"), Color("#523c26"), Color(0.86, 0.95, 0.98, 0.85), 0.0, "tree_fern", Color.BLACK],
	"ferrum": [3, Color("#4a3a34"), Color("#33241e"), Color(1.0, 0.36, 0.06, 0.95), 2.6, "basalt", Color("#ff6a1e")],
	"voltara": [4, Color("#4c4860"), Color("#38344a"), Color(0.55, 0.75, 1.0, 0.7), 1.6, "charged_crystal", Color("#8fd8ff")],
	"solara": [4, Color("#b09468"), Color("#94703e"), Color(0.95, 0.8, 0.5, 0.75), 0.05, "sun_crystal", Color.BLACK],
}

const DRY := ["ferrum", "voltara", "solara"]

const FALL := "shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec4 col : source_color = vec4(1.0);
uniform float glow = 0.0;
uniform float len = 8.0;
uniform float fast = 1.0;
varying float vv;
void vertex() {
	vv = UV.y;
	float w = sin(TIME * 1.3 + UV.y * 5.0) * 0.05 + sin(TIME * 2.1 + UV.y * 9.0) * 0.03;
	VERTEX.x += w * UV.y;
	NORMAL = normalize(NORMAL + vec3(0.0, 0.6, 0.0));
}
void fragment() {
	float t = TIME * fast;
	// the falling threads get faster and thinner on the way down
	float y = sqrt(vv + 0.02) * len * 0.35 - t * 0.42;
	float a = texture(noise3, vec3(UV.x * 0.55, y * 0.30, 0.2)).r;
	float b = texture(noise3, vec3(UV.x * 1.7, y * 0.85, 0.7)).g;
	float c = texture(noise3, vec3(UV.x * 0.4, y * 0.12, t * 0.02)).b;
	float th = a * 0.55 + b * 0.45;
	float edge = smoothstep(0.0, 0.24, UV.x) * smoothstep(1.0, 0.76, UV.x);
	float open = mix(0.18, 0.47, vv);
	float al = smoothstep(open, open + 0.2, th) * edge * smoothstep(1.0, 0.72, vv) * smoothstep(0.0, 0.015, vv + 0.01);
	ALBEDO = col.rgb * mix(0.72, 1.12, smoothstep(0.4, 0.75, b));
	EMISSION = col.rgb * glow * mix(0.5, 1.4, c) * mix(0.6, 1.3, b);
	ALPHA = al * col.a;
	ROUGHNESS = 0.6;
}
"
static var _fall_sh: Shader

var world: SphereWorld
var list: Array = []             # RockKit.Isle, all of them
var crystals: Array = []         # {node, at, id, taken}
var falls: Array = []            # {foot, node}
var t := 0.0
var pending: Array = []           # islands whose meadow still has to grow (the meadow is made later)


func setup(w: SphereWorld) -> void:
	world = w
	name = "Isles"
	if not KIND.has(w.pid):
		set_process(false)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(w.pid + "isles") + 3
	var n: int = KIND[w.pid][0]
	var used: Array = []
	for g in n:
		var best := Vector3.ZERO
		var best_v := INF
		for tries in 90:
			var d: Vector3
			if g == 0:
				# the first garden is in sight of the landing place
				var b := SphereTerrain.surface_basis(w.landing_dir.normalized(), rng.randf() * TAU)
				d = w.landing_dir.normalized().rotated(b.x, rng.randf_range(24.0, 38.0) / w.radius).normalized()
			else:
				d = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			var v := _rough(d)
			if g > 0 and d.angle_to(w.landing_dir) * w.radius < 60.0:
				continue
			for o: Vector3 in used:
				if o.angle_to(d) * w.radius < 70.0:
					v = INF
			if v < best_v:
				best_v = v
				best = d
		await w._breathe()
		if best_v < 900.0:
			used.append(best)
			await _garden(rng, best, g)


## The meadow of the planet exists now: it grows on the islands too
func grow() -> void:
	for e: Array in pending:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(e[0])
		_grass(rng, e[1], e[2], int(e[3]))
		await world._breathe()
	pending.clear()


## How well a sky garden fits here: flat, dry, no water, nothing big standing around (less = better)
func _rough(d: Vector3) -> float:
	var tr := world.terrain
	if not tr.is_dry(d):
		return INF
	var h0 := tr.height(d)
	var bad := 0.0
	var b := SphereTerrain.surface_basis(d, 0.0)
	for i in 8:
		var a := i * TAU / 8.0
		var q := (d * world.radius + (b.x * cos(a) + b.z * sin(a)) * 9.0).normalized()
		if not tr.is_dry(q):
			return INF
		var dh := tr.height(q) - h0
		bad += absf(dh) + (6.0 if dh > 4.0 else 0.0)
	for s: Array in world.site_marks():
		if (s[0] as Vector3).distance_to(d * world.radius) < 16.0:
			return INF
	if not tr.refuge.is_empty() and d.angle_to(tr.refuge[1]) * world.radius < float(tr.refuge[2]) + 10.0:
		return INF
	return bad


func _isle(rng: RandomNumberGenerator, dir: Vector3, top: float, r: float, deep: float) -> RockKit.Isle:
	var o := RockKit.Isle.new()
	o.up = dir
	o.pos = dir * top
	var b := SphereTerrain.surface_basis(dir, rng.randf() * TAU)
	o.ex = b.x
	o.ez = b.z
	o.r = r
	o.deep = deep
	o.ph = rng.randf() * TAU
	o.hill = clampf(r * 0.06, 0.05, 0.32)
	list.append(o)
	return o


## One garden: stepping islands in a spiral, the big island in the middle, a few loners
func _garden(rng: RandomNumberGenerator, d0: Vector3, g: int) -> void:
	var gr := world.radius + world.terrain.height(d0)
	var b := SphereTerrain.surface_basis(d0, rng.randf() * TAU)
	var rise := minf(1.25, 0.42 * 7.2 * 7.2 / (2.0 * world.gravity))
	var big_r := rng.randf_range(5.0, 6.4)
	var hgt := rng.randf_range(8.2, 9.8)
	var big := _isle(rng, d0, gr + hgt, big_r, big_r * 0.62)
	await _dress(rng, big, 2, g)
	await world._breathe()
	var steps := int(ceil((hgt - 0.7) / rise))
	var a := rng.randf() * TAU
	var turn := 1.0 if rng.randf() < 0.5 else -1.0
	# from the top down: the last step is one jump below the rim
	var prev_r := 0.0
	for i in steps:
		var top := hgt - rise * (i + 1) + rng.randf_range(-0.08, 0.08)
		var r := rng.randf_range(1.1, 1.65)
		var out := big_r * 1.12 + r + rng.randf_range(0.9, 1.25) + i * 0.32
		if i > 0:
			a += turn * (prev_r + r + rng.randf_range(0.95, 1.35)) / out
		prev_r = r
		var dir := (d0 * (gr + top) + (b.x * cos(a) + b.z * sin(a)) * out).normalized()
		var tr := gr + top
		var here := world.radius + world.terrain.height(dir)
		if tr < here + 0.35:
			break                       # (the hillside is already as high as this step)
		await _dress(rng, _isle(rng, dir, tr, r, r * rng.randf_range(0.75, 1.05)), 1, g)
		await world._breathe()
		if i == steps - 1 and tr - here > rise * 1.15:
			steps += 1                  # (not reached here: loops are fixed, see the extra steps below)
			var t2 := tr
			var a2 := a
			while t2 - here > rise * 1.1:
				t2 -= rise
				a2 += turn * (r * 2.0 + 1.1) / out
				var dir2 := (d0 * t2 + (b.x * cos(a2) + b.z * sin(a2)) * out).normalized()
				here = world.radius + world.terrain.height(dir2)
				if t2 < here + 0.35:
					break
				await _dress(rng, _isle(rng, dir2, t2, r, r * 0.9), 1, g)
				await world._breathe()
	# a second, smaller garden higher up beside the big one, and some rocks that only float there
	var a3 := a + PI * rng.randf_range(0.7, 1.3)
	var up_r := rng.randf_range(2.2, 2.9)
	var o3 := big_r * 1.1 + up_r + 1.1
	await _dress(rng, _isle(rng, (d0 * (gr + hgt) + (b.x * cos(a3) + b.z * sin(a3)) * o3).normalized(), gr + hgt + rise * 1.1, up_r, up_r * 0.95), 1, g)
	await world._breathe()
	for i in 7:
		var a4 := rng.randf() * TAU
		var o4 := rng.randf_range(big_r + 5.0, big_r + 11.0)
		var r4 := rng.randf_range(0.35, 0.9)
		await world._breathe()
		await _dress(rng, _isle(rng, (d0 * (gr + hgt) + (b.x * cos(a4) + b.z * sin(a4)) * o4).normalized(), gr + hgt + rng.randf_range(0.5, 6.0), r4, r4 * 1.3), 0, g)


# ================================================================== looks
func _dress(rng: RandomNumberGenerator, o: RockKit.Isle, rank: int, g: int) -> void:
	var k: Array = KIND[world.pid]
	var node := Node3D.new()
	node.transform = Transform3D(Basis(o.ex, o.up, o.ez), o.pos)
	add_child(node)
	var ms: Array = RockKit.moss_of(world.pid)
	var mat := RockKit.material(k[1], (ms[0] as Color).darkened(0.62), clampf(float(ms[1]) + 0.25, 0.0, 1.0), -0.75, k[2], Color(k[6]) * 0.8)
	var mi := MeshInstance3D.new()
	mi.mesh = RockKit.isle_mesh(o)
	mi.material_override = mat
	mi.visibility_range_end = 95.0 if rank > 0 else 60.0
	node.add_child(mi)
	if rank == 2:
		await world._breathe()
	_roots(rng, o, node, k, rank)
	if rank == 2:
		await world._breathe()
	pending.append([rng.randi(), o, node, rank])
	# nothing grows through the islands: plants and rocks under them make room
	world.clear_for_isle(o.pos, o.r * 1.2 + 0.6, o.deep + 0.8)
	if rank < 2:
		return
	# ---- the big island: its plant, a few stones, the fall, the crystal
	WorldProps.palette = world._palette(o.up)
	for i in 3:
		var a := rng.randf() * TAU
		var q := o.r * rng.randf_range(0.45, 0.7)
		var kind := str(k[5]) if i < 2 else "boulder"
		var pn: Node3D = world._prop_node(kind, false)
		pn.scale = Vector3.ONE * world.prop_scale(kind) * (0.8 if kind in ["palm_tree", "tree_fern"] else 0.62)
		var x := cos(a) * q
		var z := sin(a) * q
		pn.position = Vector3(x, o.top(x, z) - 0.05, z)
		pn.rotation.y = rng.randf() * TAU
		node.add_child(pn)
		world._limit_distance(pn, 60.0)
		await world._breathe()
	# (Dec 26) nothing runs off the floating rocks on the planets after Verdis: they are bone dry
	if world.pid not in DRY:
		_fall(rng, o, node, k)
		await world._breathe()
	var id := "sky%d" % g
	if not Game.is_found(world.pid, id):
		_crystal(o, node, id, k)


## Roots and vines hanging out of the underside
func _roots(rng: RandomNumberGenerator, o: RockKit.Isle, node: Node3D, k: Array, rank: int) -> void:
	var kit := Suit.Kit.new()
	var cnt := [3, 9, 34][rank] as int
	var gl: Color = k[6]
	var ms: Array = RockKit.moss_of(world.pid)
	var leaf := (ms[0] as Color)
	var bark := (k[2] as Color).darkened(0.25)
	for i in cnt:
		var a := rng.randf() * TAU
		var e := o.edge(a) * (rng.randf_range(0.86, 1.0) if i % 2 == 0 else sqrt(rng.randf()) * 0.85)
		var x := cos(a) * e
		var z := sin(a) * e
		var y0 := o.bottom(x, z) + 0.15 if i % 2 == 1 else o.top(x, z) - 0.12
		var ln := rng.randf_range(0.5, 1.6) * clampf(o.r * 0.5, 0.45, 1.7)
		var path := []
		var dx := rng.randf_range(-0.25, 0.25)
		var dz := rng.randf_range(-0.25, 0.25)
		var over := 0.14 if i % 2 == 0 else 0.0
		var green := i % 2 == 0
		var wild := 0.25 if green else 0.85
		for s in 5:
			var q := s / 4.0
			path.append(Vector3(x + cos(a) * over * minf(1.0, q * 4.0) + sin(q * 5.0 + i) * dx * wild, y0 - ln * q * q * 0.6 - ln * q * 0.4, z + sin(a) * over * minf(1.0, q * 4.0) + cos(q * 4.0 + i) * dz * wild))
		if green:
			kit.add(Suit.hose(path, 0.012, 4), leaf.darkened(0.3), 1.0)
		else:
			# a root: thick at the top, thin at the tip, with side roots
			_taper(kit, path, 0.05 * clampf(o.r * 0.4, 0.5, 1.3), bark)
			for sr in 3:
				var bi := 1 + sr
				var bp: Vector3 = path[bi]
				var ba := rng.randf() * TAU
				var bl := ln * 0.28
				_taper(kit, [bp, bp + Vector3(cos(ba) * bl * 0.4, -bl * 0.35, sin(ba) * bl * 0.4), bp + Vector3(cos(ba) * bl * 0.55, -bl, sin(ba) * bl * 0.55)], 0.018, bark)
		if green:
			# leaves in pairs along the vine
			for s in 9:
				var q := (s + 0.7) / 9.0
				var fi := q * 4.0
				var i0 := mini(int(fi), 3)
				var p: Vector3 = (path[i0] as Vector3).lerp(path[i0 + 1], fi - i0)
				var ang := s * 2.4 + i
				var ls := rng.randf_range(0.05, 0.1)
				var d := Vector3(cos(ang), -0.5, sin(ang)).normalized()
				var sd := d.cross(Vector3.UP).normalized() * ls * 0.42
				kit.add(Suit._plain(PackedVector3Array([p, p + d * ls * 0.55 + sd, p + d * ls, p + d * ls * 0.55 - sd]),
					PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]), PackedInt32Array([0, 1, 2, 0, 2, 3])), leaf.lightened(rng.randf() * 0.15), 1.0)
		elif gl.r + gl.g + gl.b > 0.1:
			kit.add(CMesh.ball(0.035, 6, 4), gl, 0.0, Suit.at(path[4]))
	var mi := MeshInstance3D.new()
	mi.mesh = kit.mesh()
	mi.material_override = _root_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 38.0
	node.add_child(mi)


func _taper(kit: Suit.Kit, path: Array, r: float, col: Color) -> void:
	var m := Suit.hose(path, r, 5)
	var a := Geo.arrays(m, 0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var ring := i / 6
		var c: Vector3 = path[ring]
		v[i] = c + (v[i] - c) * (1.0 - 0.85 * ring / float(path.size() - 1))
	kit.add(Suit._plain(v, a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX]), col, 1.0)


static var _rm: ShaderMaterial
static func _root_mat() -> ShaderMaterial:
	if _rm == null:
		_rm = ShaderMaterial.new()
		_rm.shader = ShaderStore.of("shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
void vertex() { VERTEX.xz += vec2(sin(TIME * 1.1 + VERTEX.x * 2.0), cos(TIME * 0.9 + VERTEX.z * 2.0)) * 0.03 * clamp(-VERTEX.y, 0.0, 1.5); }
void fragment() {
	vec3 c = COLOR.rgb;
	c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	ALBEDO = c; ROUGHNESS = 0.85; SPECULAR = 0.2; BACKLIGHT = c * 0.4;
	EMISSION = c * (1.0 - step(0.5, COLOR.a)) * 2.2;
}")
	return _rm


## The meadow of the planet on top of the island
func _grass(rng: RandomNumberGenerator, o: RockKit.Isle, node: Node3D, rank: int) -> void:
	var md := world.meadow
	if md == null or md.near_meshes.is_empty():
		return
	var tr := world.terrain
	var zone := tr.zone_f(o.up)
	var zc := tr.meadow_zone_col(o.up, zone)
	var cover := clampf(float(md.conf["cover"]) + 0.25, 0.35, 1.0)
	var step := 0.39
	var m := int(ceil(o.r * 1.35 / step))
	var buf := PackedFloat32Array()
	var cnt := 0
	var fb := PackedFloat32Array()
	var fc := 0
	var kinds: Array = md.flowers.filter(func(q: Dictionary) -> bool: return not bool(q["dry"]))
	var fl: Dictionary = {} if kinds.is_empty() else kinds[rng.randi() % kinds.size()]
	for i in range(-m, m + 1):
		for j in range(-m, m + 1):
			var x := (i + rng.randf_range(-0.45, 0.45)) * step
			var z := (j + rng.randf_range(-0.45, 0.45)) * step
			if not o.inside(Vector3(x, 0, z), -0.10) or rng.randf() > cover:
				continue
			var y := o.top(x, z) - 0.02
			var a := rng.randf() * TAU
			var gp := o.at(x, y, z)
			var c := md.t.meadow.colour(gp, zone, zc)
			var q := Vector2(x, z).length() / o.r
			var hk := rng.randf_range(0.7, 1.15) * lerpf(1.0, 0.78, q)
			buf.append_array(PackedFloat32Array([cos(a), 0, sin(a), x, 0, 1, 0, y, -sin(a), 0, cos(a), z, c.r, c.g, c.b, hk]))
			cnt += 1
			if not fl.is_empty() and rng.randf() < 0.22:
				var s := rng.randf_range(0.65, 1.0)
				var fcol := Color(fl["col"]).lerp(fl["col2"], rng.randf() * 0.2)
				fb.append_array(PackedFloat32Array([cos(a) * s, 0, sin(a) * s, x + 0.1, 0, s, 0, y, -sin(a) * s, 0, cos(a) * s, z + 0.1, 1, 1, 1, 1, fcol.r, fcol.g, fcol.b, 1.0]))
				fc += 1
	if cnt == 0:
		return
	var vi := rng.randi() % md.near_meshes.size()
	var box := AABB(Vector3(-o.r * 1.3, -0.6, -o.r * 1.3), Vector3(o.r * 2.6, 1.6, o.r * 2.6))
	for lod in 3:
		_mm([md.near_meshes, md.mid_meshes, md.far_meshes][lod][vi], buf, cnt, false, node, [0.0, Meadow.NEAR + o.r * 0.5, Meadow.MIDDLE][lod], [Meadow.NEAR + o.r * 0.5, Meadow.MIDDLE, 34.0][lod], box)
	if fc > 0:
		_mm((fl["meshes"] as Array)[0], fb, fc, true, node, 0.0, Meadow.FLOWER_NEAR + o.r * 0.5, box)
		_mm(fl["light"], fb, fc, true, node, Meadow.FLOWER_NEAR + o.r * 0.5, 26.0, box)


func _mm(mesh: Mesh, buf: PackedFloat32Array, cnt: int, custom: bool, node: Node3D, from: float, to: float, box: AABB) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = cnt
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	node.add_child(mi)


## Water (or sand, light, lava ...) that runs over the rim and falls apart on the way down
func _fall(rng: RandomNumberGenerator, o: RockKit.Isle, node: Node3D, k: Array) -> void:
	if _fall_sh == null:
		_fall_sh = ShaderStore.of(FALL)
	var a := rng.randf() * TAU
	var e := o.edge(a)
	var out := Vector3(cos(a), 0, sin(a))
	var rim := o.at(out.x * e, 0, out.z * e)
	var drop := rim.length() - (world.radius + world.terrain.height(rim.normalized()))
	if drop < 2.0:
		return
	var w := 1.5
	var side := Vector3(-out.z, 0, out.x)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var id := PackedInt32Array()
	var rows := 18
	for i in rows + 1:
		var v := i / float(rows)
		# starts a little inland, runs over the rim, then a throwing curve down
		var x := e - 0.9 + 1.05 * smoothstep(0.0, 0.14, v) + sqrt(maxf(0.0, v - 0.1)) * 0.5
		var y := (o.top(out.x * minf(x, e), out.z * minf(x, e)) + 0.05) if x < e else 0.0
		if v > 0.1:
			y = o.top(out.x * e, out.z * e) - pow((v - 0.1) / 0.9, 1.35) * drop
		var ww := w * lerpf(0.55, 1.0, smoothstep(0.0, 0.3, v)) * lerpf(1.0, 1.45, v)
		for s in 5:
			var u := s / 4.0
			var c := out * (x + 0.12 * sin(u * PI)) + side * (u - 0.5) * ww + Vector3(0, y, 0)
			vs.append(c)
			ns.append(out)
			uv.append(Vector2(u, v))
	for i in rows:
		for s in 4:
			var q := i * 5 + s
			id.append_array(PackedInt32Array([q, q + 5, q + 1, q + 1, q + 5, q + 6]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = id
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mt := ShaderMaterial.new()
	mt.shader = _fall_sh
	mt.set_shader_parameter("noise3", Looks.noise3())
	mt.set_shader_parameter("col", k[3])
	mt.set_shader_parameter("glow", k[4])
	mt.set_shader_parameter("len", drop)
	mt.set_shader_parameter("fast", {"ferrum": 0.45, "pebble": 0.8}.get(world.pid, 1.0))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 80.0
	node.add_child(mi)
	falls.append({"foot": o.at(out.x * (e + 0.7), 0, out.z * (e + 0.7)).normalized(), "node": mi, "col": k[3], "t": rng.randf()})


func _crystal(o: RockKit.Isle, node: Node3D, id: String, k: Array) -> void:
	var gl := Color(k[6])
	if gl.r + gl.g + gl.b < 0.1:
		gl = Color("#ffd86a")
	var h := Node3D.new()
	h.position = Vector3(0, o.top(0, 0) + 1.15, 0)
	node.add_child(h)
	for i in 5:
		var c := MeshInstance3D.new()
		c.mesh = CMesh.crystal(0.62 if i == 0 else 0.3, 0.13 if i == 0 else 0.06, 6)
		c.material_override = WorldProps.std(gl.lerp(Color.WHITE, 0.25), 0.12, 0.1, gl, 1.7)
		if i > 0:
			var a := i * TAU / 4.0
			c.position = Vector3(cos(a) * 0.26, -0.05, sin(a) * 0.26)
			c.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)
		c.position.y -= 0.3 if i == 0 else 0.15
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.add_child(c)
	var l := OmniLight3D.new()
	l.light_color = gl
	l.light_energy = 1.6
	l.omni_range = 5.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 25.0
	l.distance_fade_length = 8.0
	h.add_child(l)
	crystals.append({"node": h, "at": o.at(0, o.top(0, 0) + 0.9, 0), "id": id, "taken": false, "y": h.position.y, "col": gl})


func _process(delta: float) -> void:
	t += delta
	var p := world.player_pos()
	for c: Dictionary in crystals:
		if bool(c["taken"]):
			continue
		var h: Node3D = c["node"]
		h.rotation.y = t * 0.8
		h.position.y = float(c["y"]) + sin(t * 1.6) * 0.07
		if p.distance_to(c["at"]) < 1.5:
			c["taken"] = true
			var up := (c["at"] as Vector3).normalized()
			for i in 6:
				var b := SphereTerrain.surface_basis(up, i * TAU / 6.0)
				Effects.sparks(world, (c["at"] as Vector3) + b.x * 0.3, (up + b.x * 0.5).normalized(), 1.0)
			var tw := h.create_tween()
			tw.tween_property(h, "scale", Vector3.ONE * 1.6, 0.18).set_ease(Tween.EASE_OUT)
			tw.tween_property(h, "scale", Vector3.ONE * 0.01, 0.25).set_ease(Tween.EASE_IN)
			tw.tween_callback(h.queue_free)
			world.play_sfx("crystal", 0.55)
			crystal_taken.emit(c["at"], str(c["id"]))


# ================================================================== being solid
func _near(p: Vector3, o: RockKit.Isle, more: float) -> bool:
	var d := p - o.pos
	var reach := o.r * 1.3 + more
	return d.length_squared() < reach * reach + 40.0 and absf(d.dot(o.ex)) < reach and absf(d.dot(o.ez)) < reach


## The highest island top under p that feet at radius `feet` can stand on (they are at most
## `step` below it); -INF = none
func floor_r(p: Vector3, feet: float, step: float) -> float:
	var best := -INF
	for o: RockKit.Isle in list:
		if not _near(p, o, 0.0):
			continue
		var l := o.local(p)
		if not o.inside(l):
			continue
		var top := o.at(l.x, o.top(l.x, l.z), l.z).length()
		if top <= feet + step and top > best:
			best = top
	return best


## Somebody of height h and radius rad moves from a to b: keeps them out of the sides and
## stops their head at the underside. Returns [new place, did the head hit?]
func keep_out(a: Vector3, b: Vector3, h: float, rad: float, step: float) -> Array:
	var bump := false
	for o: RockKit.Isle in list:
		if not _near(b, o, rad + 0.5):
			continue
		var l := o.local(b)
		if not o.inside(l, rad * 0.8):
			continue
		var top := o.top(l.x, l.z)
		if l.y >= top - step:
			continue                       # on top of it (or landing on it)
		var under := o.bottom(l.x, l.z)
		if l.y + h <= under:
			continue                       # walking under it
		var la := o.local(a)
		if la.y + h <= o.bottom(la.x, la.z) + 0.05 and o.inside(la, rad * 0.8):
			# came up from below: the head hits the rock
			var low := minf(under, o.bottom(la.x, la.z))
			b = a if (b - a).dot(o.up) <= 0.0 else a + (b - a) - o.up * (b - a).dot(o.up)
			var lb := o.local(b)
			if lb.y + h > o.bottom(lb.x, lb.z):
				b = a - o.up * maxf(0.0, la.y + h - low)
			bump = true
			continue
		# the side: slide along the rim
		var ang := atan2(l.z, l.x)
		var e := o.edge(ang) + rad * 0.8 + 0.01
		var flat := Vector2(l.x, l.z)
		var want := flat.normalized() * e
		var move := (want - flat)
		# under a slanting belly only the part at body height counts
		b += o.ex * move.x + o.ez * move.y if move.length() < 0.5 else (a - b)
	return [b, bump]


## Is this point inside an island (the camera must not be)?
func solid(p: Vector3) -> bool:
	for o: RockKit.Isle in list:
		if not _near(p, o, 0.2):
			continue
		var l := o.local(p)
		if o.inside(l, 0.12) and l.y < o.top(l.x, l.z) + 0.12 and l.y > o.bottom(l.x, l.z) - 0.12:
			return true
	return false
