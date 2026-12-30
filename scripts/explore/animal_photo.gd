class_name AnimalPhoto
extends Node
## Pictures of animals for the field guide and the fusion lab: the real 3D animal (as on its
## planet) in its own little scene, photographed once. One picture per frame, so a guide with
## forty pages opens at once and fills up while you look at it.

var shots := {}                  # species id -> SubViewport
var todo: Array = []             # [picture, species id]
var px := Vector2i(256, 208)


## (Dec 25) All pictures were taken once (tools/photo_bake.gd): nothing has to be built for them now
static var fresh := false
static var _kept := {}
static var _open := false


static func kept(sid: String) -> Texture2D:
	if fresh:
		return null
	if not _open:
		_open = true
		if ResourceLoader.exists("res://art/animals.res"):
			_kept = load("res://art/animals.res").get_meta("d", {})
	var v: Variant = _kept.get(sid)
	if v is PackedByteArray:
		var img := Image.new()
		if img.load_webp_from_buffer(v) != OK:
			return null
		img.generate_mipmaps()
		_kept[sid] = ImageTexture.create_from_image(img)
		return _kept[sid]
	return v as Texture2D


func into(pic: TextureRect, sid: String) -> void:
	var tex := kept(sid)
	if tex != null:
		pic.texture = tex
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		return
	if shots.has(sid):
		pic.texture = (shots[sid] as SubViewport).get_texture()
	else:
		todo.append([pic, sid])


func _process(_delta: float) -> void:
	while not todo.is_empty():
		var q: Array = todo.pop_front()
		if not is_instance_valid(q[0]):
			continue
		var pic: TextureRect = q[0]
		var sid: String = q[1]
		var had := shots.has(sid)
		if not had:
			_shoot(sid)
		pic.texture = (shots[sid] as SubViewport).get_texture()
		pic.modulate.a = 0.0
		pic.create_tween().tween_property(pic, "modulate:a", 1.0, 0.25)
		if not had:
			return


func _shoot(sid: String) -> void:
	var t0 := Time.get_ticks_usec()
	var vp := SubViewport.new()
	vp.size = px
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c9c7bd")
	env.ambient_light_energy = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# a warm lamp in front, a cool one from behind that draws the outline
	for l: Array in [[Vector3(-42, 28, 0), Color("#fff2dc"), 2.5], [Vector3(-25, 205, 0), Color("#9cc4ff"), 1.5]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = l[0]
		lamp.light_color = l[1]
		lamp.light_energy = l[2]
		vp.add_child(lamp)
	var a := Wildlife.new()
	# (a picture only: the animal never runs its behaviour - that needs a planet around it)
	a.process_mode = Node.PROCESS_MODE_DISABLED
	a.setup(sid, null, Vector3.UP * 10.0, 7)
	a.transform = Transform3D.IDENTITY
	vp.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	var box := CreatureStage.bounds(a)
	var ext := maxf(box.size.y, maxf(box.size.x, box.size.z))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.01
	vp.add_child(cam)
	var look := box.get_center()
	cam.position = look + Vector3(0.95, 0.38, 0.85).normalized() * (ext * 3.0 + 2.0)
	cam.look_at(look, Vector3.UP)
	# as large as fits: the corners of its box as the camera sees them
	var hi := Vector2.ZERO
	for i in 8:
		var c := cam.global_basis.inverse() * (box.get_endpoint(i) - look)
		hi = hi.max(Vector2(absf(c.x), absf(c.y)))
	cam.size = maxf(maxf(hi.y, hi.x * float(px.y) / float(px.x)) * 2.0 * 0.94, 0.05)
	shots[sid] = vp
	# (rendered for a moment, then the picture stays as it is; bound to the viewport itself, not a
	# lambda: if the window closes first, Godot drops the connection with the viewport)
	get_tree().create_timer(0.5).timeout.connect(vp.set.bind(&"render_target_update_mode", SubViewport.UPDATE_DISABLED))
	Prof.took("photo of %s" % sid, t0)
