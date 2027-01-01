class_name CreatureStage
extends SubViewportContainer
## A small lit 3D stage that shows one creature on a round pedestal: key, fill and rim light,
## a soft sky for reflections on the metal, slow turntable, drag with the mouse to turn it.

signal clicked

var vp: SubViewport
var pivot: Node3D
var cam: Camera3D
var model: CreatureModel
var rim_light: DirectionalLight3D
var turntable := true
var yaw := -0.6
var dragging := false
var drag_moved := 0.0
var cam_height := 0.6
var cam_dist := 3.0


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#1a1f3a")
	sm.sky_horizon_color = Color("#3a3550")
	sm.ground_bottom_color = Color("#0c0a12")
	sm.ground_horizon_color = Color("#2a2434")
	sky.sky_material = sm
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#141629")
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a09f9a")
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color("#ffe8cc")
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-35), 0)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("#c3ccd0")
	fill.light_energy = 0.3
	fill.rotation = Vector3(deg_to_rad(-20), deg_to_rad(120), 0)
	vp.add_child(fill)
	rim_light = DirectionalLight3D.new()
	rim_light.light_energy = 0.9
	rim_light.rotation = Vector3(deg_to_rad(-15), deg_to_rad(180), 0)
	vp.add_child(rim_light)
	_pedestal()
	pivot = Node3D.new()
	vp.add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 32.0
	vp.add_child(cam)


func _pedestal() -> void:
	var iron := CreatureLook.metal(CreatureLook.kit("ferrum"))
	var brass := CreatureLook.metal(CreatureLook.kit("pebble"), "metal2")
	var base := MeshInstance3D.new()
	base.mesh = CMesh.cyl(1.25, 1.35, 0.16, 48)
	base.material_override = iron
	base.position = Vector3(0, -0.08, 0)
	vp.add_child(base)
	var rim := MeshInstance3D.new()
	rim.mesh = CMesh.cyl(1.36, 1.36, 0.04, 48)
	rim.material_override = brass
	rim.position = Vector3(0, -0.13, 0)
	vp.add_child(rim)
	var ring := MeshInstance3D.new()
	ring.mesh = CMesh.ring(1.05, 1.1, 48)
	ring.material_override = CreatureLook.glow(Color("#58d8ff"), 1.2, 0.3)
	ring.position = Vector3(0, 0.005, 0)
	ring.rotation.y = PI / 6.0
	vp.add_child(ring)


func set_creature(m: CreatureModel) -> void:
	if model:
		model.queue_free()
	model = m
	pivot.add_child(m)
	# the rim light takes the colour of the creature's elements
	var c := Color.WHITE
	for e: String in m.elements:
		c = c.lerp(Color(CreatureLook.kit(e)["glow"]), 0.5)
	rim_light.light_color = c
	var box := bounds(m)
	cam_height = box.get_center().y
	var ext := maxf(box.size.y, maxf(box.size.x, box.size.z) * 0.8)
	cam_dist = maxf(1.6, ext * 2.3)
	_place_cam()


## Box around everything the creature is made of (its rest pose)
static func bounds(m: Node3D) -> AABB:
	if m.has_meta("box"):
		return m.get_meta("box")
	var box := AABB()
	var first := true
	var all := PackedVector3Array()
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh is ImmediateMesh:
			continue
		var xf := m.global_transform.affine_inverse() * mi.global_transform
		var b := xf * mi.get_aabb()
		if mi.skin != null and mi.get_node_or_null(mi.skeleton) is Skeleton3D:
			# (Dec 24) an animated mesh: where its points really are now, not the wide box it is culled with
			var sb := _skinned(mi, mi.get_node(mi.skeleton))
			if sb.size == Vector3.ZERO:
				continue
			b = xf * sb
			all.append_array(xf * _pts)
		else:
			var bc := b.get_center()
			for q in 8:
				var g := TAU * q / 8.0
				all.append(bc + Vector3(cos(g) * b.size.x * 0.5, 0, sin(g) * b.size.z * 0.5))
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	if first:
		return AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 1, 1))
	# how far it really reaches sideways from its middle (a round glass has to hold it)
	var mid := box.get_center()
	var far := 0.0
	for p in all:
		far = maxf(far, Vector2(p.x - mid.x, p.z - mid.z).length())
	m.set_meta("reach", far)
	m.set_meta("box", box)             # (Dec 25: measured once - it reads every point of the model)
	return box


static var _pts := PackedVector3Array()

## The box around a sample of an animated mesh's points in the pose it has now
static func _skinned(mi: MeshInstance3D, sk: Skeleton3D) -> AABB:
	var few: Array = mi.mesh.get_meta("few", [])
	if few.is_empty():
		few = sample(Geo.arrays(mi.mesh, 0))
		mi.mesh.set_meta("few", few)
	var v: PackedVector3Array = few[0]
	if v.is_empty():
		return AABB()
	var bo: PackedInt32Array = few[1]
	var we: PackedFloat32Array = few[2]
	var st := bo.size() / v.size()
	var pose: Array[Transform3D] = []
	for i in mi.skin.get_bind_count():
		var bn := mi.skin.get_bind_bone(i)
		if bn < 0:
			bn = sk.find_bone(mi.skin.get_bind_name(i))
		pose.append((sk.get_bone_global_pose(bn) if bn >= 0 else Transform3D.IDENTITY) * mi.skin.get_bind_pose(i))
	var out := AABB()
	var first := true
	_pts = PackedVector3Array()
	for i in v.size():
		var p := Vector3.ZERO
		var sum := 0.0
		for j in st:
			var w := we[i * st + j]
			if w > 0.0 and bo[i * st + j] < pose.size():
				p += (pose[bo[i * st + j]] * v[i]) * w
				sum += w
		if sum < 0.5:
			continue
		p /= sum
		_pts.append(p)
		if first:
			out = AABB(p, Vector3.ZERO)
			first = false
		else:
			out = out.expand(p)
	return out


## (Dec 27) About 700 points of an animated mesh with their bones: taken once, then every creature made of the same
## parts is measured without asking the graphics chip for them (only points that belong to a triangle - parts of
## the animal may be cut away)
static func sample(arr: Array) -> Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if v.is_empty() or arr[Mesh.ARRAY_BONES] == null:
		return [PackedVector3Array(), PackedInt32Array(), PackedFloat32Array()]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var st := bo.size() / v.size()
	var ix: Variant = arr[Mesh.ARRAY_INDEX]
	var n: int = (ix as PackedInt32Array).size() if ix != null else v.size()
	var o := [PackedVector3Array(), PackedInt32Array(), PackedFloat32Array()]
	for q in range(0, n, maxi(1, n / 700)):
		var i: int = ix[q] if ix != null else q
		o[0].append(v[i])
		o[1].append_array(bo.slice(i * st, i * st + st))
		o[2].append_array(we.slice(i * st, i * st + st))
	return o


func play(s: String) -> void:
	if model:
		model.play(s)


func _place_cam() -> void:
	var target := Vector3(0, cam_height, 0)
	cam.position = target + Vector3(0, cam_dist * 0.32, cam_dist)
	cam.look_at(target, Vector3.UP)


func _process(delta: float) -> void:
	if turntable and not dragging:
		yaw += delta * 0.35
	pivot.rotation.y = yaw


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			dragging = true
			drag_moved = 0.0
		else:
			dragging = false
			if drag_moved < 6.0:
				clicked.emit()
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm and dragging:
		yaw += mm.relative.x * 0.01
		drag_moved += absf(mm.relative.x) + absf(mm.relative.y)
		accept_event()
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		cam_dist = maxf(1.2, cam_dist * 0.9)
		_place_cam()
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		cam_dist = minf(9.0, cam_dist * 1.1)
		_place_cam()


func snapshot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(path)
