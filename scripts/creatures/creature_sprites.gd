class_name CreatureSprites
extends Node
## Shows the 3D creatures in the 2D screens (battle board, bench, army, hybreeding):
## every creature on screen gets a small transparent 3D picture of itself (own SubViewport),
## animated (idle / walk / attack / hurt). (Dec 26) Every one that is shown is drawn anew for every
## picture of the screen (when there are very many: every second one), in as many pixels as it takes
## up there; those not shown for a while are put away, the creature itself goes back to the CrewBank.

const PER_FRAME := 14          # pictures re-rendered per frame
const KEEP := 3.0              # seconds a picture lives without being shown

static var _inst: CreatureSprites = null
static var aa := Viewport.MSAA_4X    # (the tests on a computer without a graphics chip do without)

var entries := {}              # key -> {vp, model, pose, used, px}
var queue: Array = []          # requests waiting to be built: [key, u, px, base key]
var best := {}                 # base key (the creature without the picture size) -> key of its picture
var order: Array = []
var turn := 0
var clock := 0.0


static func inst() -> CreatureSprites:
	if _inst == null or not is_instance_valid(_inst):
		_inst = CreatureSprites.new()
		_inst.name = "CreatureSprites"
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child.call_deferred(_inst)
	return _inst


## Picture size (pixels) for a creature drawn with radius r on screen
static func px_for(r: float) -> int:
	var scale := float(DisplayServer.window_get_size().y) / 720.0
	var want := r * 3.1 * scale * 1.12
	for b: int in [96, 128, 160, 192, 224, 256, 320, 384, 448, 512]:
		if want <= b:
			return b
	return 640


static var _glow: GradientTexture2D


static func tier_of(u: Dictionary) -> int:
	var lvl := int(u.get("lvl", 1))
	return 2 if lvl >= Game.TIER_LEVELS[2] else (1 if lvl >= Game.TIER_LEVELS[1] else 0)


## Draws the creature standing on point c (radius r). Returns false if the picture is not
## ready yet (then the caller draws something else this frame).
static func draw(ci: CanvasItem, u: Dictionary, c: Vector2, r: float, facing: float, pose: String) -> bool:
	var me := inst()
	var px := px_for(r)
	var bkey := CrewBank.key_of(u)
	var key := "%s|%d" % [bkey, px]
	if not me.entries.has(key):
		# a picture of this creature in another size is used meanwhile (scaled): a creature
		# walking nearer or further on the 3D board never vanishes or flickers. A new one is
		# only made when the old one is clearly too small (or there is none yet).
		var have := str(me.best.get(bkey, ""))
		var have_ok := have != "" and me.entries.has(have)
		if not have_ok or int(me.entries[have]["px"]) * 1.30 < px:
			var waiting := false
			for q: Array in me.queue:
				if q[0] == key:
					waiting = true
			if not waiting:
				me.queue.append([key, u, px, bkey])
		if not have_ok:
			return false
		key = have
	var e: Dictionary = me.entries[key]
	e["used"] = me.clock
	var p := pose if pose != "" else "idle"
	if p != str(e["pose"]):
		e["pose"] = p
		var model: CreatureModel = e["model"]
		# a short attack / hit is played to the end, not cut off when the pose ends
		if p in ["attack", "hurt"] or not (model.state in ["attack", "hurt"]):
			model.play(p)
	var vp: SubViewport = e["vp"]
	var d := r * 3.1
	var anchor := c + Vector2(0, r * 0.95)
	var rect := Rect2(anchor - Vector2(d * 0.5, d * float(e["foot"])), Vector2(d, d))
	if facing < 0.0:
		rect.size.x = -d          # (mirrored in its place: Godot keeps the corner)
	_light(ci, u, c, r)
	ci.draw_texture_rect(vp.get_texture(), rect, false)
	return true


static func _light(ci: CanvasItem, u: Dictionary, c: Vector2, r: float) -> void:
	# (Dec 24) a soft light behind it: also a dark creature stands out from a dark page
	if _glow == null:
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0.55))
		gr.add_point(0.45, Color(1, 1, 1, 0.26))
		gr.set_color(gr.get_point_count() - 1, Color(1, 1, 1, 0.0))
		_glow = GradientTexture2D.new()
		_glow.gradient = gr
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	var gc := Color(Chimera.GROW.get(str(u["species"][0]), Chimera.GROW["solara"])[2]).lerp(Color("#b8c4d8"), 0.55) if not u.get("umbra", false) else Color("#c06aa8")
	ci.draw_texture_rect(_glow, Rect2(c - Vector2(r * 1.55, r * 1.55), Vector2(r * 3.1, r * 3.0)), false, Color(gc, 0.62))


func _exit_tree() -> void:
	for e: Dictionary in entries.values():
		CrewBank.give(e["model"])
	entries.clear()
	CrewBank.clear()


func _process(delta: float) -> void:
	clock += delta
	# build a waiting picture (the first ones at once)
	var t0 := Time.get_ticks_usec()
	while not queue.is_empty() and Time.get_ticks_usec() - t0 < 6000:
		var q: Array = queue.pop_front()
		_build(str(q[0]), q[1], int(q[2]), str(q[3]))
	if queue.is_empty():
		CrewBank.pump(delta)
	# forget pictures nobody shows any more
	order.clear()
	for key: String in entries.keys():
		var e: Dictionary = entries[key]
		var idle := clock - float(e["used"])
		if idle > KEEP:
			CrewBank.give(e["model"])
			(e["vp"] as SubViewport).queue_free()
			entries.erase(key)
			if str(best.get(e["bkey"], "")) == key:
				best.erase(e["bkey"])
			continue
		# (not on the screen just now: it stands still)
		var on := idle < 0.5
		(e["model"] as Node).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		if on:
			order.append(key)
	for i in mini(PER_FRAME, order.size()):
		turn = (turn + 1) % order.size()
		(entries[order[turn]]["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


## The little studio of one picture
static func stage(px: int, els: Array) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = aa
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a8a7a2")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key_l := DirectionalLight3D.new()
	key_l.light_color = Color("#fff0dc")
	key_l.light_energy = 1.3
	key_l.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-60), 0)
	vp.add_child(key_l)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.8
	rim.rotation = Vector3(deg_to_rad(-15), deg_to_rad(150), 0)
	var c := Color.WHITE
	for e: String in els:
		c = c.lerp(Color(CreatureLook.kit(e)["glow"]), 0.5)
	rim.light_color = c
	vp.add_child(rim)
	return vp


func _build(key: String, u: Dictionary, px: int, bkey: String) -> void:
	var t0 := Time.get_ticks_usec()
	_picture(key, u, px, bkey)
	Prof.took("little picture", t0)


func _picture(key: String, u: Dictionary, px: int, bkey: String) -> void:
	var vp := stage(px, u["species"])
	add_child(vp)
	var model := CrewBank.take(u)
	vp.add_child(model)
	# side-on three-quarter view, the creature looking to the right of the picture
	var box := CreatureStage.bounds(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var dir := Vector3(-1.0, 0.32, 0.55).normalized()
	# (Dec 24) the whole creature fits into its picture, whatever its shape; `foot` = where it stands in it
	var ax := dir.cross(Vector3.UP).normalized() * -1.0
	var ay := dir.cross(ax).normalized()
	if ay.y < 0.0:
		ay = -ay
	var x0 := INF
	var x1 := -INF
	var y0 := INF
	var y1 := -INF
	for q in 8:
		var p := box.position + box.size * Vector3(q & 1, (q >> 1) & 1, (q >> 2) & 1)
		x0 = minf(x0, p.dot(ax))
		x1 = maxf(x1, p.dot(ax))
		y0 = minf(y0, p.dot(ay))
		y1 = maxf(y1, p.dot(ay))
	var h := maxf(maxf(x1 - x0, y1 - y0) * 0.97, 1.0)
	cam.size = h
	var look := ax * (x0 + x1) * 0.5 + ay * (y0 + y1) * 0.5 + dir * box.get_center().dot(dir)
	cam.position = look + dir * 6.0
	cam.look_at(look, Vector3.UP)
	var ground := Vector3(box.get_center().x, maxf(box.position.y, 0.0), box.get_center().z)
	var foot := clampf(0.5 + ((y0 + y1) * 0.5 - ground.dot(ay)) / h, 0.5, 1.0)
	entries[key] = {"foot": foot, "vp": vp, "model": model, "pose": "idle", "used": clock, "px": px, "bkey": bkey}
	# the biggest picture of the creature is the one used for every size
	var old := str(best.get(bkey, ""))
	if old == "" or not entries.has(old) or int(entries[old]["px"]) < px:
		best[bkey] = key
