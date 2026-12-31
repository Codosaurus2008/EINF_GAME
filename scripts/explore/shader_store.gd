class_name ShaderStore
## (Dec 24) Every shader is prepared by the graphics driver only once per session: it stays here when
## you leave a planet. (Before, the driver threw it away and had to prepare it all again on the next
## landing - with all kinds of light that took more than 20 seconds.)

static var _by_code := {}        # program text -> Shader
static var _kept := {}           # kind of standard material -> an empty copy that keeps its program


static func of(code: String) -> Shader:
	if not _by_code.has(code):
		var s := Shader.new()
		s.code = code
		_by_code[code] = s
	return _by_code[code]


## Materials with the same key share one program of the graphics driver
static func key(m: Material) -> String:
	var sm := m as ShaderMaterial
	if sm != null:
		return "own %d" % (sm.shader.get_instance_id() if sm.shader != null else 0)
	var b := m as BaseMaterial3D
	if b == null:
		return ""
	# (everything that makes the engine write a different program for a standard material)
	return str([b.transparency, b.blend_mode, b.cull_mode, b.depth_draw_mode, b.shading_mode, b.diffuse_mode, b.specular_mode,
		b.billboard_mode, b.billboard_keep_scale, b.texture_filter, b.texture_repeat, b.grow, b.proximity_fade_enabled, b.distance_fade_mode,
		b.emission_enabled, b.emission_operator, b.emission_on_uv2, b.normal_enabled, b.rim_enabled, b.clearcoat_enabled, b.anisotropy_enabled, b.ao_enabled,
		b.heightmap_enabled, b.subsurf_scatter_enabled, b.backlight_enabled, b.refraction_enabled, b.detail_enabled,
		b.vertex_color_use_as_albedo, b.vertex_color_is_srgb, b.uv1_triplanar, b.uv2_triplanar, b.no_depth_test, b.use_point_size, b.fixed_size,
		b.disable_receive_shadows, b.disable_ambient_light, b.disable_fog, b.shadow_to_opacity, b.roughness_texture_channel, b is ORMMaterial3D])


static func keep(m: Material) -> void:
	var sm := m as ShaderMaterial
	if sm != null:
		if sm.shader != null and not _by_code.has(sm.shader.code):
			_by_code[sm.shader.code] = sm.shader
		return
	var b := m as BaseMaterial3D
	if b == null or _kept.has(key(b)):
		return
	var c := b.duplicate() as BaseMaterial3D
	for i in BaseMaterial3D.TEXTURE_MAX:
		c.set_texture(i, null)
	c.next_pass = null
	_kept[key(b)] = c


## Everything that is drawn in this screen (it is about to be left): when you come back, nothing has
## to be prepared again
static func keep_all(n: Node) -> void:
	var ci := n as CanvasItem
	if ci != null and ci.material != null:
		keep(ci.material)
	var we := n as WorldEnvironment
	if we != null and we.environment != null and we.environment.sky != null and we.environment.sky.sky_material != null:
		keep(we.environment.sky.sky_material)
	var gi := n as GeometryInstance3D
	if gi != null:
		keep(gi.material_override)
		keep(gi.material_overlay)
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
			for k in (gi as MeshInstance3D).get_surface_override_material_count():
				keep((gi as MeshInstance3D).get_surface_override_material(k))
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		elif gi is CPUParticles3D:
			mesh = (gi as CPUParticles3D).mesh
		if mesh != null:
			for k2 in mesh.get_surface_count():
				keep(mesh.surface_get_material(k2))
	for c in n.get_children(true):
		keep_all(c)


## (Dec 24) Godot makes four general versions of every new shader that are never drawn - they were more
## than half of the waiting time on the first landing. It skips them when its store already has a file
## for the shader: an empty one for every shader of the game (ProgramList) goes in here, before the
## first picture. Files from earlier versions lose the kinds of light that no longer exist (each of
## them was loaded again at every start). If anything does not fit, Godot simply works as usual.
static func prepare() -> void:
	var v := Engine.get_version_info()
	if "%d.%d.%d" % [v["major"], v["minor"], v["patch"]] != ProgramList.ENGINE or not RenderingServer.get_current_rendering_driver_name().begins_with("opengl3"):
		return
	var store := "user://shader_cache/"
	if not DirAccess.dir_exists_absolute(store):
		return
	var id := str(hash(str(ProgramList.NAMES) + str(ProgramList.KEYS)))
	for kind: String in ProgramList.NAMES:
		id += " " + ",".join(DirAccess.get_directories_at(store + kind))
	var mark := store + "sunward.txt"
	if FileAccess.file_exists(mark) and FileAccess.get_file_as_string(mark) == id:
		return
	var t0 := Time.get_ticks_msec()
	var made := 0
	var slim := 0
	for kind2: String in ProgramList.NAMES:
		var empty := PackedByteArray()
		var n := int(ProgramList.VARIANTS[kind2])
		empty.resize(12 + 4 * n)
		empty.encode_u32(0, 0x43534C47)            # "GLSC", version 3, n lists with nothing in them
		empty.encode_u32(4, 3)
		empty.encode_u32(8, n)
		var names := str(ProgramList.NAMES[kind2])
		for dir: String in DirAccess.get_directories_at(store + kind2):
			for i in names.length() / 40:
				var path := store + kind2 + "/" + dir + "/" + names.substr(i * 40, 40) + ".cache"
				if not FileAccess.file_exists(path):
					_write(path, empty)
					made += 1
				elif kind2 == "SceneShaderGLES3" and _slim(path):
					slim += 1
	_write(mark, id.to_utf8_buffer())
	print("PROGRAMS store prepared: %d new, %d slimmed, %d ms" % [made, slim, Time.get_ticks_msec() - t0])


static func _write(path: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(b)


static func _slim(path: String) -> bool:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 12 or b.decode_u32(0) != 0x43534C47 or b.decode_u32(4) != 3:
		return false
	var out := b.slice(0, 12)
	var less := false
	var at := 12
	for i in b.decode_u32(8):
		if at + 4 > b.size():
			return false
		var count := b.decode_u32(at)
		at += 4
		var part := PackedByteArray()
		var left := 0
		for j in count:
			if at + 12 > b.size():
				return false
			var size := b.decode_u32(at + 8)
			var end := at + 12 + (size + 4 if size > 0 else 0)
			if end > b.size():
				return false
			if size > 0 and b.decode_u64(at) in ProgramList.KEYS:
				part.append_array(b.slice(at, end))
				left += 1
			else:
				less = true
			at = end
		var head := PackedByteArray()
		head.resize(4)
		head.encode_u32(0, left)
		out.append_array(head)
		out.append_array(part)
	if less:
		_write(path, out)
	return less
