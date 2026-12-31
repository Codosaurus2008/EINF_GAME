class_name Programs
extends RefCounted
## (Dec 25) What the graphics chip has to learn: every kind of surface needs a program of the graphics
## driver, in every kind of light it can stand in. The driver makes them the first time they are drawn
## (20 to 1000 ms each) and keeps them on the disk. After an update they are all new: that made the
## first landing slow and jerky. Now the game knows the whole list (art/programs.res, written by
## tools/load_time.gd with dump=1) and has it done once, on a page of its own (Commission).

const STOCK := "res://art/programs.res"

static var seen := {}                # kind -> true: ready in this session (ExploreScreen._warm_shaders)
static var noting := false
static var noted := {}               # kind -> [how, material] (the tool)


## One small thing that shows a surface: `how` = one / many (drawn many at once) / text...
static func thing(how: String, m: Material) -> GeometryInstance3D:
	if how.begins_with("text"):
		var tx := Label3D.new()
		tx.text = "01"
		tx.font = UI.bold_font()
		tx.font_size = 64
		tx.pixel_size = 0.002
		tx.outline_size = 0
		tx.shaded = how[4] == "1"
		tx.double_sided = how[5] == "1"
		return tx
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	if how == "many":
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var o := MultiMeshInstance3D.new()
		o.multimesh = mm
		o.material_override = m
		return o
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = m
	return n


static func note(key: String, how: String, m: Material) -> void:
	if noting and not noted.has(key):
		noted[key] = [how, m]


## The list as a file: the texts of the game's own shaders, empty copies of the standard materials
static func save(path: String) -> int:
	var texts: Array = []
	var plain: Array = []
	var list: Array = []
	for key: String in noted:
		var m: Material = noted[key][1]
		var sm := m as ShaderMaterial
		if sm != null:
			if sm.shader == null:
				continue
			var i := texts.find(sm.shader.code)
			if i < 0:
				i = texts.size()
				texts.append(sm.shader.code)
			list.append([noted[key][0], i])
		elif m != null:
			var c := m.duplicate() as BaseMaterial3D
			for t in BaseMaterial3D.TEXTURE_MAX:
				c.set_texture(t, null)
			c.next_pass = null
			plain.append(c)
			list.append([noted[key][0], -plain.size()])
		else:
			list.append([noted[key][0], 1 << 20])
	var r := Resource.new()
	r.set_meta("texts", PackedStringArray(texts))
	r.set_meta("plain", plain)
	r.set_meta("list", list)
	ResourceSaver.save(r, path, ResourceSaver.FLAG_COMPRESS)
	return list.size()


## [how, material] for everything on the list
static func stock() -> Array:
	if not ResourceLoader.exists(STOCK):
		return []
	var r := load(STOCK)
	var texts: PackedStringArray = r.get_meta("texts")
	var plain: Array = r.get_meta("plain")
	var o: Array = []
	for q: Array in r.get_meta("list"):
		var i := int(q[1])
		if i == 1 << 20:
			o.append([q[0], null])
		elif i < 0:
			o.append([q[0], plain[-i - 1]])
		else:
			var m := ShaderMaterial.new()
			m.shader = ShaderStore.of(texts[i])
			o.append([q[0], m])
	return o


static func key_of(how: String, m: Material) -> String:
	return how if m == null else (("many " if how == "many" else "") + ShaderStore.key(m))


## What has to be the same for the programs on the disk to be any good: the list, the engine, the driver
const EDITION := 10                        # (one more whenever Commission learns something new)

static func mark(edition := EDITION, list := "") -> String:
	return "%d %s %s %s %s" % [edition, FileAccess.get_md5(STOCK) if list == "" else list, Engine.get_version_info()["string"], RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()]


const DONE := "user://shader_cache/commissioned.txt"


static func needed() -> bool:
	return RenderingServer.get_current_rendering_driver_name().begins_with("opengl3") and FileAccess.file_exists(STOCK) and not (FileAccess.file_exists(DONE) and FileAccess.get_file_as_string(DONE) == mark())


## Everything but the newest rooms has been learned already
## Everything but the news of this edition is on the disk: then only those are shown
const LAST_LIST := "70a0cface79029383bc73dd943d266e6"         # the list of the edition before ("" = everything has to be learned anew)
const NEWS := ["20.5, 77.0, 37.0", "float land = fw.z"]              # what is new in it (pieces of the texts)

static func nearly() -> bool:
	return LAST_LIST != "" and FileAccess.file_exists(DONE) and FileAccess.get_file_as_string(DONE) == mark(EDITION - 1, LAST_LIST)


static func news() -> Array:
	return stock().filter(func(q: Array) -> bool:
		var sm := q[1] as ShaderMaterial
		return sm != null and sm.shader != null and NEWS.any(func(s: String) -> bool: return sm.shader.code.contains(s)))


static func finished() -> void:
	var f := FileAccess.open(DONE, FileAccess.WRITE)
	if f != null:
		f.store_string(mark())


## A tiny room with the air and the light of a planet, where the surfaces are shown one after the other,
## each in the three kinds of light. Commission does it as fast as it can; on the days after that the
## programs only have to be fetched from the disk: that happens unseen while you look at the map.
class Room:
	extends Node
	const LIGHTS := [[false, false], [true, true], [false, true]]       # your lamp, a lamp near by (ExploreScreen.LIGHT_STATES)
	var vp: SubViewport
	var lamp: SpotLight3D
	var fill: OmniLight3D
	var stock: Array = []
	var at := 0                      # so many things are done
	var light := 0                   # the ones shown now: in which light
	var shown: Array = []
	var quiet := false
	var main: Node
	var last := 0
	var slow := 0                    # so many pictures took long
	var wait := 0.0

	func _init() -> void:
		stock = Programs.stock()
		vp = SubViewport.new()
		vp.size = Vector2i(96, 54)
		vp.own_world_3d = true
		vp.scaling_3d_scale = 0.85
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var we := WorldEnvironment.new()
		we.environment = SphereWorld.air()
		vp.add_child(we)
		var sun := SphereWorld.sunlight()
		RenderingServer.directional_shadow_atlas_set_size(2048, true)      # (the menus keep theirs)
		sun.basis = Basis.looking_at(Vector3(0.3, -1.0, -0.4).normalized(), Vector3.UP)
		vp.add_child(sun)
		var cam := Camera3D.new()
		cam.near = 0.05
		cam.far = 6000.0
		vp.add_child(cam)
		lamp = SpotLight3D.new()
		lamp.spot_range = 30.0
		lamp.spot_angle = 50.0
		lamp.shadow_enabled = true
		cam.add_child(lamp)
		fill = OmniLight3D.new()
		fill.omni_range = 60.0
		fill.light_energy = 0.5
		cam.add_child(fill)

	func _ready() -> void:
		vp.msaa_3d = Viewport.MSAA_2X if Gfx.sharp() and not Gfx.plain else Viewport.MSAA_DISABLED     # (as on the planets)

	## The next surfaces, or the same ones in the next light; false = that was all
	func step(many := 1) -> bool:
		if light == 0:
			for g: Node in shown:
				g.queue_free()
			shown = []
			while at < stock.size() and shown.size() < many:
				var q: Array = stock[at]
				at += 1
				if Programs.seen.has(Programs.key_of(q[0], q[1])):
					continue
				var n := Programs.thing(q[0], q[1])
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				n.position = Vector3(shown.size() * 0.5 - 1.0, 0, -12.0)
				vp.add_child(n)
				shown.append(n)
				if q[1] != null:
					ShaderStore.keep(q[1])
				n.set_meta("key", Programs.key_of(q[0], q[1]))
			if shown.is_empty():
				return false
		lamp.visible = LIGHTS[light][0]
		fill.visible = LIGHTS[light][1]
		light = (light + 1) % 3
		if light == 0:
			for g2: Node in shown:
				Programs.seen[g2.get_meta("key")] = true
		return true

	## (on the map. A long picture may have other reasons - after it there is a short rest; only when it
	## happens again and again the programs are not on the disk after all, and this is not the moment)
	func _process(delta: float) -> void:
		if not quiet:
			return
		var ms := main.get("screen") as MapScreen
		wait = maxf(0.0, wait - delta)
		var on := ms != null and ms.ship_state == "map" and ms.t > 1.5 and wait <= 0.0 and main.get("pod_open") == null
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		var now := Time.get_ticks_usec()
		if on and at > 2 and last > 0 and now - last > Programs.patience:
			slow += 1
			wait = 0.6
			if slow > 14:
				quiet = false
				queue_free()
				return
		last = now if on else 0
		if on and not step():
			print("PROGRAMS fetched on the map: %d kinds, %d long pictures" % [at, slow])
			queue_free()


static var _quiet_done := false
static var patience := 90000          # µs: a picture that takes longer was too long


static func fetch_quietly(m: Node) -> void:
	if _quiet_done or needed() or not RenderingServer.get_current_rendering_driver_name().begins_with("opengl3") or not ResourceLoader.exists(STOCK):
		return
	_quiet_done = true
	var r := Room.new()
	r.main = m
	r.quiet = true
	m.add_child(r)
