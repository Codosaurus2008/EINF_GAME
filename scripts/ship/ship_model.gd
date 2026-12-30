class_name ShipModel
extends Node3D
## (Dec 24) Your mother ship, the SUNWARD, as a real model (nose +x, 12 long): a long spine with
## tanks and cargo, a turning living ring, the hangar with its big window, solar wings, two engines
## and the bridge up front. Used on the galaxy map (Portrait takes the picture) - inside is Hangar.

static var _mesh: Array = []        # [hull, ring]
var ring: Node3D
var flames: Array = []
var t := 0.0
const BRIDGE := Vector3(3.41, 0.91, 0.0)      # (the map flies the camera in here)


static func meshes() -> Array:
	if not _mesh.is_empty():
		return _mesh
	var W := Suit.HARD
	var O := Suit.ORANGE
	var D := Suit.DARK
	var G := Suit.GREY
	var X := Vector3(0, 0, -PI * 0.5)       # turned shapes along +x
	var k := Suit.Kit.new()
	# --- spine: truss, tanks, hangar, bridge
	k.add(Suit.turned([Vector2(0.001, 4.35), Vector2(0.30, 4.28), Vector2(0.62, 3.95), Vector2(0.80, 3.45), Vector2(0.86, 2.9), Vector2(0.86, 1.55), Vector2(0.80, 1.45), Vector2(0.62, 1.40)], 36), W, Suit.SHELL, Suit.at(Vector3.ZERO, X))
	k.add(Suit.turned([Vector2(0.868, 2.72), Vector2(0.882, 2.70), Vector2(0.882, 2.50), Vector2(0.868, 2.48)], 36), O, Suit.SHELL, Suit.at(Vector3.ZERO, X))
	k.add(Suit.turned([Vector2(0.868, 1.82), Vector2(0.882, 1.80), Vector2(0.882, 1.70), Vector2(0.868, 1.68)], 36), D, Suit.RUBBER, Suit.at(Vector3.ZERO, X))
	# bridge: a dome on top of the bow
	k.add(Suit.ball(1.0, 26, 16), W, Suit.SHELL, Suit.at(Vector3(3.15, 0.62, 0), Vector3.ZERO, Vector3(0.62, 0.42, 0.46)))
	k.add(Suit.ball(1.0, 26, 16), Color("#8a663a"), Suit.GLOW, Suit.at(Vector3(3.36, 0.80, 0), Vector3(0, 0, -0.35), Vector3(0.36, 0.23, 0.36)))
	for z: float in [-0.20, 0.0, 0.20]:
		k.add(Suit.hose([Vector3(3.02, 1.05, z), Vector3(3.36, 1.06, z * 1.1), Vector3(3.68, 0.84, z), Vector3(3.74, 0.66, z * 0.9)], 0.020, 6), W, Suit.SHELL)
	# hangar window in the side
	for i in 4:
		k.add(Suit.rbox(Vector3(0.20, 0.16, 0.03), 0.03, 3), Color("#7d5a34"), Suit.GLOW, Suit.at(Vector3(1.75 + i * 0.46, -0.05, 0.845)))
		k.add(Suit.rbox(Vector3(0.225, 0.19, 0.022), 0.04, 3), D, Suit.RUBBER, Suit.at(Vector3(1.75 + i * 0.46, -0.05, 0.835)))
	for i in 9:
		k.add(Suit.ball(0.024, 8, 6), Color("#d0a060"), Suit.GLOW, Suit.at(Vector3(1.7 + i * 0.21, 0.52, 0.70)))
	k.add(Suit.hose([Vector3(-4.3, 0.0, 0), Vector3(1.5, 0.0, 0)], 0.20, 14), G, Suit.SHELL)
	for i in 15:
		var x := -4.2 + i * 0.38
		k.add(CMesh.ring(0.25, 0.30, 20), D, Suit.METAL, Suit.at(Vector3(x, 0, 0), X))
	for s: float in [-1.0, 1.0]:
		for q: float in [-1.0, 1.0]:
			k.add(Suit.hose([Vector3(-4.3, s * 0.33, q * 0.33), Vector3(1.45, s * 0.33, q * 0.33)], 0.028, 6), G, Suit.METAL)
		for i in 7:
			k.add(Suit.hose([Vector3(-4.2 + i * 0.8, s * 0.33, 0.33), Vector3(-3.8 + i * 0.8, -s * 0.33, 0.33)], 0.017, 5), G, Suit.METAL)
	# fuel tanks and cargo pods
	for i in 3:
		for s: float in [-1.0, 1.0]:
			var x2 := -3.65 + i * 0.86
			k.add(Suit.turned([Vector2(0.001, 0.40), Vector2(0.18, 0.37), Vector2(0.27, 0.27), Vector2(0.29, 0.15), Vector2(0.29, -0.15), Vector2(0.27, -0.27), Vector2(0.18, -0.37), Vector2(0.001, -0.40)], 22), [Retro.ORANGE, W, Retro.SLATE][i], Suit.SHELL, Suit.at(Vector3(x2, s * 0.62, 0), X))
			k.add(Suit.turned([Vector2(0.293, 0.05), Vector2(0.302, 0.04), Vector2(0.302, -0.04), Vector2(0.293, -0.05)], 22), O, Suit.SHELL, Suit.at(Vector3(x2, s * 0.62, 0), X))
	# --- engines
	k.add(Suit.turned([Vector2(0.55, -4.25), Vector2(0.66, -4.35), Vector2(0.70, -4.8), Vector2(0.55, -5.05), Vector2(0.001, -5.08)], 30), W, Suit.SHELL, Suit.at(Vector3.ZERO, X))
	for y: float in [0.416, -0.312]:
		k.add(Suit.turned([Vector2(0.10, -4.95), Vector2(0.16, -5.05), Vector2(0.20, -5.2), Vector2(0.30, -5.55), Vector2(0.33, -5.70), Vector2(0.30, -5.70), Vector2(0.15, -5.15)], 26), G, Suit.METAL, Suit.at(Vector3(0, y, 0), X))
		for i in 6:
			k.add(CMesh.ring(0.19 + i * 0.022, 0.215 + i * 0.022, 24), D, Suit.METAL, Suit.at(Vector3(-5.14 - i * 0.09, y, 0), X))
		k.add(Suit.ball(0.17, 14, 10), Color("#d98a4a"), Suit.GLOW, Suit.at(Vector3(-5.42, y, 0), Vector3.ZERO, Vector3(0.5, 1, 1)))
	# --- solar wings
	for s: float in [-1.0, 1.0]:
		k.add(Suit.hose([Vector3(-2.75, s * 0.9, 0), Vector3(-2.75, s * 2.45, 0)], 0.035, 8), G, Suit.METAL)
		for i in 2:
			for j in 3:
				k.add(Suit.rbox(Vector3(0.52, 0.215, 0.012), 0.010, 1), Color("#3a4350"), Suit.SHELL, Suit.at(Vector3(-2.75 + (i - 0.5) * 1.16, s * (1.20 + j * 0.46), 0.0)))
				for g in 5:
					k.add(Suit.rbox(Vector3(0.006, 0.205, 0.014), 0.004, 1), Color("#8f9aa4"), Suit.METAL, Suit.at(Vector3(-2.75 + (i - 0.5) * 1.16 - 0.40 + g * 0.20, s * (1.20 + j * 0.46), 0.0)))
	# antennas, docking port under the bow, name
	k.add(Suit.turned([Vector2(0.02, 0.14), Vector2(0.20, 0.10), Vector2(0.34, 0.0), Vector2(0.26, 0.05), Vector2(0.03, 0.10)], 26), W, Suit.SHELL, Suit.at(Vector3(1.55, 1.18, 0.0), Vector3(0.2, 0, 0.5)))
	k.add(Suit.hose([Vector3(1.60, 0.82, 0), Vector3(1.56, 1.14, 0)], 0.03, 6), G, Suit.METAL)
	k.add(Suit.hose([Vector3(2.4, 0.86, 0), Vector3(2.35, 1.55, 0)], 0.012, 5), G, Suit.METAL)
	k.add(Suit.ball(0.035, 8, 6), Color("#c03a26"), Suit.GLOW, Suit.at(Vector3(2.35, 1.57, 0)))
	k.add(Suit.turned([Vector2(0.24, 0.0), Vector2(0.27, -0.05), Vector2(0.27, -0.22), Vector2(0.20, -0.24)], 22), G, Suit.METAL, Suit.at(Vector3(2.6, -0.82, 0)))
	k.add(CMesh.ring(0.20, 0.25, 24), Color("#64884e"), Suit.PLASTIC, Suit.at(Vector3(2.6, -1.06, 0)))
	# --- the living ring turns around the spine
	var r := Suit.Kit.new()
	var path := []
	for i in 72:
		var a := TAU * i / 72.0
		path.append(Vector3(0, cos(a) * 1.92, sin(a) * 1.92))
	r.add(Suit.hose(path, 0.25, 14, 1.0, true), W, Suit.SHELL)
	for off: float in [-0.16, 0.16]:
		var p2 := []
		for i in 72:
			var a := TAU * i / 72.0
			p2.append(Vector3(off, cos(a) * 2.115, sin(a) * 2.115))
		r.add(Suit.hose(p2, 0.035, 6, 1.0, true), O if off < 0.0 else D, Suit.SHELL)
	for i in 40:
		var a := TAU * i / 40.0
		for off: float in [-0.19, 0.19]:
			r.add(Suit.rbox(Vector3(0.012, 0.045, 0.075), 0.012, 2), Color("#86643a") if (i * 7) % 5 != 0 else Color("#4a4c44"), Suit.GLOW, Transform3D(Basis(Vector3.RIGHT, a), Vector3(off * 1.28, cos(a) * 1.95, sin(a) * 1.95)))
	for i in 6:
		var a := TAU * i / 6.0
		r.add(Suit.hose([Vector3(0, cos(a) * 0.3, sin(a) * 0.3), Vector3(0, cos(a) * 1.70, sin(a) * 1.70)], 0.070, 10), G, Suit.SHELL)
		r.add(Suit.rbox(Vector3(0.17, 0.12, 0.30), 0.06, 3), W, Suit.SHELL, Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, cos(a) * 1.92, sin(a) * 1.92)))
	r.add(Suit.turned([Vector2(0.30, 0.22), Vector2(0.40, 0.18), Vector2(0.40, -0.18), Vector2(0.30, -0.22)], 26), G, Suit.SHELL, Suit.at(Vector3.ZERO, X))
	_mesh = [k.mesh(), r.mesh()]
	return _mesh


func _ready() -> void:
	var ms := meshes()
	var mat := Suit.make_mat()
	mat.set_shader_parameter("indoor", 0.35)
	mat.set_shader_parameter("wsize", 5.0)
	var h := MeshInstance3D.new()
	h.mesh = ms[0]
	h.material_override = mat
	add_child(h)
	ring = Node3D.new()
	ring.position = Vector3(0.35, 0, 0)
	add_child(ring)
	var rm := MeshInstance3D.new()
	rm.mesh = ms[1]
	rm.material_override = mat
	ring.add_child(rm)
	for y: float in [0.416, -0.312]:
		var f := Jet.make(0.23, 1.5, Color(1.0, 0.93, 0.80), Color(1.0, 0.46, 0.14))
		f.position = Vector3(-5.42, y, 0)
		f.rotation = Vector3(0, 0, -PI * 0.5)
		add_child(f)
		flames.append(f)
	var l := Label3D.new()
	l.text = "SUNWARD"
	l.font = UI.bold_font()
	l.font_size = 96
	l.pixel_size = 0.0033
	l.modulate = Color("#9a3324")
	l.outline_size = 0
	l.shaded = true
	l.position = Vector3(2.42, 0.345, 0.835)
	l.rotation = Vector3(-0.30, 0, 0)
	add_child(l)


func _process(delta: float) -> void:
	t += delta
	ring.rotation.x = t * 0.35
	for f: Node3D in flames:
		f.scale.y = 1.3 + 0.2 * sin(t * 31.0 + f.position.y * 9.0)


## The ship seen from the side as a picture for the galaxy map: 12 x 5.2 units fill it, so places
## on the picture fit MapScreen.COCKPIT_UV and NOZZLES_UV
class Portrait extends SubViewport:
	var sun_l: DirectionalLight3D
	var n := 0
	var on := true

	## Twice as many pixels as it needs on the screen: smooth edges, and not a pixel more
	func fit(px: float) -> void:
		var w := clampi(int(ceilf(px * 2.0 / 40.0)) * 40, 240, 1440)
		if absi(w - size.x) > 39:
			size = Vector2i(w, int(w * 520.0 / 1200.0))
			render_target_update_mode = SubViewport.UPDATE_ONCE

	func _ready() -> void:
		size = Vector2i(360, 156)
		own_world_3d = true
		transparent_bg = true
		msaa_3d = Viewport.MSAA_4X
		render_target_update_mode = SubViewport.UPDATE_ONCE
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0, 0, 0, 0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#8b9099")
		env.ambient_light_energy = 0.55
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var we := WorldEnvironment.new()
		we.environment = env
		add_child(we)
		sun_l = DirectionalLight3D.new()
		sun_l.light_color = Color("#ffe6c0")
		sun_l.light_energy = 1.7
		sun_l.shadow_enabled = true
		sun_l.directional_shadow_max_distance = 40.0
		sun_l.basis = Basis.looking_at(Vector3(-0.45, -0.75, -0.6).normalized(), Vector3.UP)
		add_child(sun_l)
		var rim := DirectionalLight3D.new()
		rim.light_color = Color("#a8b6c4")
		rim.light_energy = 0.7
		rim.basis = Basis.looking_at(Vector3(0.6, 0.5, 0.5).normalized(), Vector3.UP)
		add_child(rim)
		add_child(ShipModel.new())
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.size = 12.0
		cam.position = Vector3(0, 0, 12)
		cam.far = 40.0
		add_child(cam)
		cam.make_current()

	func _process(_delta: float) -> void:
		n += 1
		if on and n % 2 == 0:
			render_target_update_mode = SubViewport.UPDATE_ONCE
