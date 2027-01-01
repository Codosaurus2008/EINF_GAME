class_name BattleFX
extends Node3D
## 3D effects of an autochess battle, one look per element, all POOLED (nothing is created or
## freed during a fight; after the first shots every effect reuses its nodes):
##
##   shot(el, from, to, on_hit)  a projectile with its own shape, speed, path and trail; on_hit
##                               is called when it arrives (the screen then shows the damage)
##   beam(el, from, to)          Solara: a light beam, instant
##   flash(el, at)               muzzle flash at the weapon
##   impact(el, at, big)         the hit: sparks / shards / spores / spray ... + a light flash
##   arc(from, to)               chain lightning between two creatures
##   ring(at, radius, col)       a shock ring on the floor (splash, death burst)
##   heal(at)                    green motes rising
##   death(el, at)               the fall of a defeated creature
##
## Element looks:
##   pebble  a lobbed stone (high arc), dust and rock chips
##   glacia  a crystal shard, frost trail, ice splinters
##   mycelia a slow glowing spore glob, drifting spores, a poison puff
##   aquora  a water bolt, droplet trail, a splash
##   verdis  a thorn, leaf trail, leaves and splinters
##   ferrum  a glowing rivet, sparks, molten sparks on impact
##   voltara a plasma orb with crackling arcs, electric sparks
##   solara  a beam of light, golden motes

const SPEED := {"pebble": 9.0, "glacia": 24.0, "mycelia": 9.5, "aquora": 18.0, "verdis": 26.0, "ferrum": 21.0, "voltara": 28.0, "solara": 0.0, "sun": 0.0}
const LOB := {"pebble": 0.35, "mycelia": 0.18, "aquora": 0.06}       # arc height per metre of range
const MAX_LIGHTS := 2

var pools := {}            # kind -> Array of nodes
var flying: Array = []     # {node, el, from, to, t, dur, lob, cb}
var timed: Array = []      # {node, t, dur, kind, ...}
var lights: Array = []
var light_i := 0
var mats := {}
var meshes := {}


# ================================================================== look of each element
static func col(el: String) -> Color:
	match el:
		"pebble": return Color("#e0b070")
		"glacia": return Color("#8ff0ff")
		"mycelia": return Color("#9dff6b")
		"aquora": return Color("#6fd8ff")
		"verdis": return Color("#b6ff5a")
		"ferrum": return Color("#ff8a2a")
		"voltara": return Color("#fff36b")
		"solara", "sun": return Color("#fff0b0")
	return Color.WHITE


func _ready() -> void:
	for i in MAX_LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 3.2
		l.light_energy = 0.0
		l.visible = false
		l.shadow_enabled = false
		add_child(l)
		lights.append({"l": l, "t": 0.0})


## Soft round texture for sparks / flashes / motes
func _dot() -> Texture2D:
	if mats.has("dot_tex"):
		return mats["dot_tex"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.55))
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 0.5)
	tx.width = 64
	tx.height = 64
	mats["dot_tex"] = tx
	return tx


## Additive, unshaded, camera-facing particle material (colour from the particles)
func _spark_mat(billboard := true) -> StandardMaterial3D:
	var key := "spark%s" % str(billboard)
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _dot()
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mats[key] = m
	return m


## Solid lit chunks (rock chips, shards, leaves) coloured by the particles
func _chunk_mat() -> StandardMaterial3D:
	if mats.has("chunk"):
		return mats["chunk"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	mats["chunk"] = m
	return m


func _glow_mat(c: Color, energy := 3.0) -> StandardMaterial3D:
	var key := "glow|" + c.to_html() + "|%.1f" % energy
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c.lightened(0.35)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	mats[key] = m
	return m


func _quad(s: float) -> QuadMesh:
	var key := "quad%.2f" % s
	if not meshes.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(s, s)
		meshes[key] = q
	return meshes[key]


func _ramp(c: Color, fade_from := 0.4) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(c.lightened(0.5), 1.0))
	g.set_color(1, Color(c, 0.0))
	g.add_point(fade_from, Color(c, 0.9))
	return g


## A particle emitter (one-shot bursts or a continuous trail), pooled by kind
func _make_particles(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.emitting = false
	var el := kind.get_slice(":", 1)
	var what := kind.get_slice(":", 0)
	var c := col(el)
	p.color_ramp = _ramp(c)
	p.mesh = _quad(0.12)
	p.material_override = _spark_mat()
	match what:
		"trail":
			p.amount = 24
			p.lifetime = 0.35
			p.one_shot = false
			p.explosiveness = 0.0
			p.direction = Vector3.UP
			p.spread = 180.0
			p.initial_velocity_min = 0.0
			p.initial_velocity_max = 0.4
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.2
			match el:
				"mycelia":
					p.lifetime = 0.8
					p.gravity = Vector3(0, 0.4, 0)
					p.scale_amount_max = 1.6
				"pebble":
					p.lifetime = 0.5
					p.color_ramp = _ramp(Color("#b09070"), 0.2)
					p.material_override = _spark_mat()
					p.scale_amount_max = 2.0
				"ferrum", "voltara":
					p.initial_velocity_max = 1.2
					p.gravity = Vector3(0, -3.0, 0)
				"glacia":
					p.lifetime = 0.5
					p.color_ramp = _ramp(Color("#e8fbff"), 0.3)
		"burst":
			p.amount = 22
			p.lifetime = 0.55
			p.one_shot = true
			p.explosiveness = 0.95
			p.direction = Vector3.UP
			p.spread = 75.0
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 3.6
			p.gravity = Vector3(0, -6.0, 0)
			p.damping_min = 1.0
			p.damping_max = 2.0
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.1
			match el:
				"pebble":
					# rock chips: solid little stones, falling
					p.mesh = CMesh.box(Vector3(0.07, 0.06, 0.08))
					p.material_override = _chunk_mat()
					p.color_ramp = null
					p.color = Color("#8a7458")
					p.gravity = Vector3(0, -9.0, 0)
					p.angular_velocity_min = -360.0
					p.angular_velocity_max = 360.0
				"glacia":
					p.mesh = CMesh.crystal(0.14, 0.025, 4)
					p.material_override = _chunk_mat()
					p.color_ramp = null
					p.color = Color("#c8f4ff")
					p.angular_velocity_min = -400.0
					p.angular_velocity_max = 400.0
				"verdis":
					p.mesh = CMesh.box(Vector3(0.1, 0.01, 0.06))
					p.material_override = _chunk_mat()
					p.color_ramp = null
					p.color = Color("#6fbf3a")
					p.gravity = Vector3(0, -2.5, 0)
					p.angular_velocity_min = -300.0
					p.angular_velocity_max = 300.0
				"mycelia":
					p.lifetime = 1.0
					p.gravity = Vector3(0, 0.5, 0)
					p.initial_velocity_max = 1.6
					p.scale_amount_max = 2.2
				"aquora":
					p.gravity = Vector3(0, -8.0, 0)
					p.initial_velocity_max = 3.0
					p.spread = 50.0
				"ferrum":
					p.mesh = _quad(0.07)
					p.initial_velocity_max = 5.0
					p.gravity = Vector3(0, -9.0, 0)
				"voltara":
					p.initial_velocity_min = 3.0
					p.initial_velocity_max = 6.0
					p.lifetime = 0.25
					p.gravity = Vector3.ZERO
					p.spread = 180.0
				_:
					p.gravity = Vector3(0, 1.0, 0)
					p.spread = 180.0
		"heal":
			p.amount = 14
			p.lifetime = 0.9
			p.one_shot = true
			p.explosiveness = 0.6
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_radius = 0.45
			p.emission_ring_inner_radius = 0.2
			p.emission_ring_height = 0.05
			p.direction = Vector3.UP
			p.spread = 10.0
			p.initial_velocity_min = 0.8
			p.initial_velocity_max = 1.4
			p.gravity = Vector3.ZERO
			p.color_ramp = _ramp(Color("#7dff9a"))
		"death":
			p.amount = 30
			p.lifetime = 1.1
			p.one_shot = true
			p.explosiveness = 0.7
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.4
			p.direction = Vector3.UP
			p.spread = 40.0
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 1.6
			p.gravity = Vector3(0, 0.6, 0)
			p.scale_amount_min = 0.8
			p.scale_amount_max = 1.8
	add_child(p)
	return p


func _take(kind: String) -> Node3D:
	if not pools.has(kind):
		pools[kind] = []
	var list: Array = pools[kind]
	for n: Node3D in list:
		if not bool(n.get_meta("busy", false)):
			n.set_meta("busy", true)
			return n
	var nn: Node3D
	match kind.get_slice(":", 0):
		"trail", "burst", "heal", "death":
			nn = _make_particles(kind)
		"proj":
			nn = _make_projectile(kind.get_slice(":", 1))
		"flashq":
			nn = _make_flash()
		"ringq":
			nn = _make_ring()
		"arcq", "beamq":
			nn = _make_line()
	nn.set_meta("busy", true)
	list.append(nn)
	return nn


func _free(n: Node3D) -> void:
	n.set_meta("busy", false)
	n.visible = false
	if n is CPUParticles3D:
		(n as CPUParticles3D).emitting = false


# ================================================================== projectiles
func _make_projectile(el: String) -> Node3D:
	var root := Node3D.new()
	var c := col(el)
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match el:
		"pebble":
			mi.mesh = CMesh.ball(0.11, 6, 4)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("#7a6a58")
			m.roughness = 0.95
			mi.material_override = m
			mi.scale = Vector3(1.0, 0.85, 1.1)
		"glacia":
			mi.mesh = CMesh.crystal(0.42, 0.05, 4)
			mi.material_override = _glow_mat(c, 2.5)
			mi.rotation.x = PI * 0.5            # the crystal's +y along the flight (+z)
		"mycelia":
			mi.mesh = CMesh.ball(0.13, 10, 6)
			mi.material_override = _glow_mat(c, 2.2)
		"aquora":
			mi.mesh = CMesh.ball(0.1, 10, 6)
			mi.material_override = _glow_mat(c, 2.0)
			mi.scale = Vector3(0.8, 0.8, 2.2)
		"verdis":
			mi.mesh = CMesh.horn(Vector3(0, 0, -0.22), Vector3(0, 0, 0.22), 0.035)
			mi.material_override = _glow_mat(Color("#8fd04a"), 1.2)
		"ferrum":
			mi.mesh = CMesh.cyl(0.05, 0.05, 0.22, 8)
			mi.material_override = _glow_mat(c, 3.5)
			mi.rotation.x = PI * 0.5
		"solara":
			mi.mesh = CMesh.cyl(0.035, 0.035, 1.5, 6)
			mi.material_override = _glow_mat(c, 4.0)
			mi.rotation.x = PI * 0.5
		_:
			mi.mesh = CMesh.ball(0.12, 10, 6)
			mi.material_override = _glow_mat(c, 4.0)
	root.add_child(mi)
	# a soft glow around the projectile (readable at a distance)
	var halo := MeshInstance3D.new()
	halo.mesh = _quad(0.5 if el != "pebble" else 0.0001)
	var hm := _spark_mat(false).duplicate() as StandardMaterial3D
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.vertex_color_use_as_albedo = false
	hm.albedo_color = Color(c, 0.55)
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	add_child(root)
	return root


## A shot from `from` to `to` (world). on_hit is called when it arrives. Returns the flight time.
func shot(el: String, from: Vector3, to: Vector3, on_hit: Callable) -> float:
	var spd := float(SPEED.get(el, 20.0))
	flash(el, from)
	if spd <= 0.0:
		beam(el, from, to)
		if on_hit.is_valid():
			on_hit.call()
		impact(el, to, false)
		return 0.0
	var dist := from.distance_to(to)
	var dur := clampf(dist / spd, 0.08, 1.2)
	var p := _take("proj:" + el)
	p.visible = true
	p.global_position = from
	var tr := _take("trail:" + el) as CPUParticles3D
	tr.visible = true
	tr.global_position = from
	tr.emitting = true
	flying.append({"node": p, "trail": tr, "el": el, "from": from, "to": to, "t": 0.0, "dur": dur, "lob": float(LOB.get(el, 0.0)) * dist, "cb": on_hit})
	return dur


## Solara's beam: a bright line from the weapon to the target, fading quickly
func beam(el: String, from: Vector3, to: Vector3) -> void:
	var b := _take("beamq") as MeshInstance3D
	b.visible = true
	_line_to(b, [from, to], 0.07)
	(b.material_override as StandardMaterial3D).albedo_color = Color(col(el), 1.0)
	timed.append({"node": b, "t": 0.0, "dur": 0.22, "kind": "beam"})
	_light(to, col(el), 2.5)


# ------------------------------------------------------------------ shots somebody else moves (ArenaView)
## A projectile with its trail; carry_to() moves it with every picture, carry_end() lets go of it
func carry(el: String, at: Vector3, size := 1.0) -> Dictionary:
	flash(el, at, 0.55 * size)
	var p := _take("proj:" + el)
	p.visible = true
	p.scale = Vector3.ONE * size
	p.global_position = at
	var tr := _take("trail:" + el) as CPUParticles3D
	tr.visible = true
	tr.global_position = at
	tr.emitting = true
	return {"node": p, "trail": tr, "el": el, "size": size}


func carry_to(c: Dictionary, at: Vector3, dir: Vector3, delta: float) -> void:
	var node: Node3D = c["node"]
	node.look_at_from_position(at, at - dir, Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.RIGHT)
	node.scale = Vector3.ONE * float(c["size"])
	if str(c["el"]) == "pebble":
		(node.get_child(0) as Node3D).rotate_x(delta * 9.0)
	(c["trail"] as Node3D).global_position = at


func carry_end(c: Dictionary) -> void:
	_free(c["node"])
	(c["node"] as Node3D).scale = Vector3.ONE
	var tr: CPUParticles3D = c["trail"]
	tr.emitting = false
	timed.append({"node": tr, "t": 0.0, "dur": tr.lifetime + 0.1, "kind": "particles"})


## A wide ray of light
func ray(el: String, from: Vector3, to: Vector3, w: float) -> void:
	for k: float in [1.0, 0.45]:
		var b := _take("beamq") as MeshInstance3D
		b.visible = true
		_line_to(b, [from, to], w * k)
		(b.material_override as StandardMaterial3D).albedo_color = Color(col(el).lerp(Color.WHITE, 1.0 - k), 0.8)
		timed.append({"node": b, "t": 0.0, "dur": 0.45, "kind": "beam"})
	_light(from.lerp(to, 0.3), col(el), 3.0)


# ================================================================== flashes, impacts
func _make_flash() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad(1.0)
	var m := _spark_mat(false).duplicate() as StandardMaterial3D
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = false
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func flash(el: String, at: Vector3, size := 0.55) -> void:
	var f := _take("flashq") as MeshInstance3D
	f.visible = true
	f.global_position = at
	(f.material_override as StandardMaterial3D).albedo_color = Color(col(el).lightened(0.3), 1.0)
	timed.append({"node": f, "t": 0.0, "dur": 0.12, "kind": "flash", "size": size})


func impact(el: String, at: Vector3, big: bool) -> void:
	var p := _take("burst:" + el) as CPUParticles3D
	p.visible = true
	p.global_position = at
	p.restart()
	p.emitting = true
	timed.append({"node": p, "t": 0.0, "dur": p.lifetime + 0.2, "kind": "particles"})
	flash(el, at, 0.9 if big else 0.6)
	if big:
		_light(at, col(el), 2.0)


func heal(at: Vector3) -> void:
	var p := _take("heal:x") as CPUParticles3D
	p.visible = true
	p.global_position = at
	p.restart()
	p.emitting = true
	timed.append({"node": p, "t": 0.0, "dur": p.lifetime + 0.2, "kind": "particles"})


func death(el: String, at: Vector3) -> void:
	var p := _take("death:" + el) as CPUParticles3D
	p.visible = true
	p.global_position = at
	p.restart()
	p.emitting = true
	timed.append({"node": p, "t": 0.0, "dur": p.lifetime + 0.2, "kind": "particles"})
	ring(Vector3(at.x, 0.08, at.z), 1.1, col(el))


# ================================================================== rings on the floor
func _make_ring() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 40
	t.ring_segments = 4
	mi.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func ring(at: Vector3, radius: float, c: Color) -> void:
	var r := _take("ringq") as MeshInstance3D
	r.visible = true
	r.global_position = at
	(r.material_override as StandardMaterial3D).albedo_color = Color(c, 1.0)
	timed.append({"node": r, "t": 0.0, "dur": 0.5, "kind": "ring", "radius": radius})


# ================================================================== lines (arcs, beams)
func _make_line() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## A ribbon through the points (always turned towards the camera), width w
func _line_to(mi: MeshInstance3D, pts: Array, w: float) -> void:
	mi.global_position = Vector3.ZERO
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3(0, 20, 20)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pts.size():
		var p: Vector3 = pts[i]
		var dir: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := dir.cross((eye - p).normalized()).normalized() * w
		im.surface_add_vertex(p - side)
		im.surface_add_vertex(p + side)
	im.surface_end()


func arc(from: Vector3, to: Vector3) -> void:
	var a := _take("arcq") as MeshInstance3D
	a.visible = true
	(a.material_override as StandardMaterial3D).albedo_color = Color(col("voltara"), 1.0)
	timed.append({"node": a, "t": 0.0, "dur": 0.22, "kind": "arc", "from": from, "to": to})
	_zig(a, from, to)
	impact("voltara", to, false)


func _zig(a: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var pts: Array = [from]
	var n := 7
	for i in range(1, n):
		var k := float(i) / n
		pts.append(from.lerp(to, k) + Vector3(randf_range(-0.18, 0.18), randf_range(-0.15, 0.2), randf_range(-0.18, 0.18)))
	pts.append(to)
	_line_to(a, pts, 0.035)


# ================================================================== short light flashes
func _light(at: Vector3, c: Color, energy: float) -> void:
	var e: Dictionary = lights[light_i]
	light_i = (light_i + 1) % lights.size()
	var l: OmniLight3D = e["l"]
	l.global_position = at + Vector3(0, 0.4, 0)
	l.light_color = c
	l.light_energy = energy
	l.visible = true
	e["t"] = 0.0
	e["e"] = energy


# ================================================================== every frame
func _process(delta: float) -> void:
	for i in range(flying.size() - 1, -1, -1):
		var f: Dictionary = flying[i]
		f["t"] = float(f["t"]) + delta
		var k := clampf(float(f["t"]) / float(f["dur"]), 0.0, 1.0)
		var from: Vector3 = f["from"]
		var to: Vector3 = f["to"]
		var pos := from.lerp(to, k) + Vector3.UP * float(f["lob"]) * 4.0 * k * (1.0 - k)
		var node: Node3D = f["node"]
		var prev := node.global_position
		node.global_position = pos
		var mv := pos - prev
		if mv.length() > 0.0005:
			node.look_at(pos + mv, Vector3.UP if absf(mv.normalized().y) < 0.98 else Vector3.RIGHT)
			node.rotate_object_local(Vector3.UP, PI)   # look_at points -z; the shapes fly along +z
		if str(f["el"]) == "pebble":
			(node.get_child(0) as Node3D).rotate_x(delta * 9.0)
		var tr: CPUParticles3D = f["trail"]
		tr.global_position = pos
		if k >= 1.0:
			_free(node)
			# the trail stops emitting and is freed once its particles are gone
			tr.emitting = false
			timed.append({"node": tr, "t": 0.0, "dur": tr.lifetime + 0.1, "kind": "particles"})
			impact(str(f["el"]), to, false)
			var cb: Callable = f["cb"]
			if cb.is_valid():
				cb.call()
			flying.remove_at(i)
	for j in range(timed.size() - 1, -1, -1):
		var e: Dictionary = timed[j]
		e["t"] = float(e["t"]) + delta
		var k2 := clampf(float(e["t"]) / float(e["dur"]), 0.0, 1.0)
		var n: Node3D = e["node"]
		match str(e["kind"]):
			"flash":
				var s := float(e["size"]) * (0.5 + k2 * 0.9)
				n.scale = Vector3.ONE * s
				var m := (n as MeshInstance3D).material_override as StandardMaterial3D
				m.albedo_color.a = 1.0 - k2
			"ring":
				var rr := float(e["radius"]) * (0.25 + 0.75 * k2)
				n.scale = Vector3(rr, 0.4, rr)
				((n as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 1.0 - k2
			"beam":
				((n as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 1.0 - k2
			"arc":
				if randf() < 0.5:
					_zig(n as MeshInstance3D, e["from"], e["to"])
				((n as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 1.0 - k2
		if k2 >= 1.0:
			_free(n)
			timed.remove_at(j)
	for e2: Dictionary in lights:
		var l: OmniLight3D = e2["l"]
		if l.visible:
			e2["t"] = float(e2["t"]) + delta
			l.light_energy = float(e2.get("e", 1.0)) * maxf(0.0, 1.0 - float(e2["t"]) / 0.18)
			if l.light_energy <= 0.01:
				l.visible = false


## Every effect of every element once, just under the floor at `at` (in view, hidden by the
## ground): their shaders and particle materials are compiled while you prepare, not with the
## first shot of the fight (that froze the game for seconds)
func warm_up(at: Vector3) -> void:
	for el: String in ["pebble", "glacia", "mycelia", "aquora", "verdis", "ferrum", "voltara", "solara"]:
		shot(el, at, at + Vector3(0.5, 0, 0), Callable())
		impact(el, at, true)
		death(el, at)
	heal(at)
	arc(at, at + Vector3(0.3, 0, 0))
	ring(at, 0.5, Color.WHITE)


## Everything stops (new round)
func clear() -> void:
	for f: Dictionary in flying:
		_free(f["node"])
		_free(f["trail"])
	flying.clear()
	for e: Dictionary in timed:
		_free(e["node"])
	timed.clear()
	for e2: Dictionary in lights:
		(e2["l"] as OmniLight3D).visible = false


func active_count() -> int:
	return flying.size() + timed.size()
