class_name ArenaStage
extends Node3D
## What an arena looks like: the ground of the planet with pools and shadows on it, rocks nobody gets
## through, crates that break, tall grass to hide in, stones all around. The rules are in ArenaMap.

const TALL := 1.15                   # the grass one hides in
## colour of the rocks, of the grass (deep, light), of the pool (deep, light), how much it glows, how fast
## it moves, colour of the crates
const LOOK := {
	"pebble": ["#857a6c", "#5e5436", "#b5a268", "#2a2622", "#5a5148", 0.0, 0.12, "#7d6a4c"],
	"glacia": ["#8fb2c6", "#6f93a8", "#dcecf3", "#0d3a55", "#4fa0c4", 0.05, 0.25, "#6c7c86"],
	"mycelia": ["#6d5a78", "#2f4a5e", "#7fb0a8", "#16301f", "#58963e", 0.12, 0.30, "#6e5a60"],
	"aquora": ["#8c8570", "#3f6426", "#9ab84c", "#0b3f55", "#3fa6b4", 0.04, 0.55, "#8a6c48"],
	"verdis": ["#6e7264", "#2c5a1e", "#7fae36", "#16301f", "#4f7a4c", 0.02, 0.22, "#76603c"],
	"ferrum": ["#54504e", "#5a3018", "#b07838", "#2c0a04", "#f2641a", 0.85, 0.35, "#5c5f66"],
	"voltara": ["#5c5a80", "#4a4a78", "#a8a4d8", "#1c1a4a", "#6f94e8", 0.6, 0.9, "#4e5068"],
	"solara": ["#b08652", "#8a6630", "#e0c070", "#8a3a06", "#f0a83c", 0.55, 0.4, "#9a7644"],
	"sun": ["#4a3026", "#6a2c10", "#d07020", "#3c0e02", "#f07a1c", 0.95, 0.6, "#5a4438"],
}
const FLOOR := "shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
uniform sampler2D mask : filter_linear, repeat_disable;   // R pool, G grass, B stone
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec2 size = vec2(37.5, 22.5);
uniform vec3 deep : source_color; uniform vec3 light : source_color; uniform vec3 line : source_color;
uniform float glow = 0.0; uniform float flow = 0.3; uniform float lit = 99.0; uniform float prep = 0.0; uniform float zone = 4.5;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float nz(vec3 p) { return texture(noise3, p).r; }
void fragment() {
	vec2 uv = lp.xz / size + 0.5;
	vec4 m = texture(mask, clamp(uv, vec2(0.002), vec2(0.998)));
	// (round corners: the pools are not square)
	vec2 o = vec2(0.62) / size;
	float soft = (texture(mask, uv + vec2(o.x, 0.0)).r + texture(mask, uv - vec2(o.x, 0.0)).r + texture(mask, uv + vec2(0.0, o.y)).r + texture(mask, uv - vec2(0.0, o.y)).r
		+ texture(mask, uv + o * 0.75).r + texture(mask, uv - o * 0.75).r + texture(mask, uv + vec2(o.x, -o.y) * 0.75).r + texture(mask, uv + vec2(-o.x, o.y) * 0.75).r) * 0.125;
	m.r = mix(m.r, soft, 0.72);
	vec2 q = abs(lp.xz) - size * 0.5;
	float out_d = max(q.x, q.y);
	float inside = 1.0 - smoothstep(-0.02, 0.02, out_d);
	float n = nz(vec3(lp.xz * 0.16, 0.3)) * 0.65 + nz(vec3(lp.xz * 0.47, 0.7)) * 0.35;
	float e = m.r * inside + (n - 0.5) * 0.9 * smoothstep(0.02, 0.35, m.r);
	float pool = smoothstep(0.47, 0.53, e);
	float shore = smoothstep(0.24, 0.47, e) * (1.0 - pool);
	vec2 w = lp.xz * 0.14;
	float a = nz(vec3(w + vec2(TIME * 0.035, TIME * 0.02) * flow, TIME * 0.05 * flow));
	float b = nz(vec3(w * 2.3 - vec2(TIME * 0.03, -TIME * 0.045) * flow, 0.4 + TIME * 0.07 * flow));
	float wave = a * 0.6 + b * 0.4;
	float crest = smoothstep(0.50, 0.66, wave);
	vec3 water = mix(deep, light, smoothstep(0.36, 0.64, wave) * 0.55 + crest * 0.25);
	// (what glows has a dark crust with bright cracks)
	float crack = 1.0 - smoothstep(0.0, 0.075, abs(wave - 0.5));
	water = mix(water, mix(deep, light, crack * 0.95 + smoothstep(0.56, 0.72, wave) * 0.5), step(0.5, glow));
	float rim = smoothstep(0.80, 0.53, e) * pool;
	water = mix(water, mix(light, vec3(0.9), 0.25), rim * 0.60);
	float stone = smoothstep(0.02, 0.85, m.b) * inside;
	float grass = smoothstep(0.05, 0.7, m.g) * inside;
	float mark = (1.0 - smoothstep(0.03, 0.06, abs(out_d + 0.35))) * step(0.34, fract((lp.x + lp.z) * 0.33)) * (0.55 + 0.45 * n);
	// while you choose: where the two teams begin, yours below
	float zd = size.y * 0.5 - zone - abs(lp.z);
	float band = (1.0 - smoothstep(-0.04, 0.04, zd)) * inside * prep;
	float edge = (1.0 - smoothstep(0.035, 0.07, abs(zd))) * inside * prep;
	float glowz = exp(min(zd, 0.0) * 0.9) * band;
	vec3 side = lp.z > 0.0 ? vec3(0.20, 0.62, 0.74) : vec3(0.78, 0.16, 0.08);
	// beyond the light it is dark, and the dark comes closer
	float d = length(lp.xz) + (nz(vec3(lp.xz * 0.11, TIME * 0.04)) - 0.5) * 2.4;
	float dark = smoothstep(lit - 0.5, lit + 1.3, d);
	float rimd = (1.0 - smoothstep(0.0, 0.5, abs(d - lit))) * step(lit, 60.0);
	vec3 col = mix(vec3(0.03, 0.025, 0.02), water, pool);
	float al = max(max(stone * 0.62, grass * 0.42), shore * 0.55);
	al = mix(al, 1.0, pool);
	col = mix(col, line, mark * (1.0 - pool));
	al = max(al, mark * 0.60);
	al = max(al, smoothstep(0.0, 5.0, out_d) * 0.30);
	float za = max(edge * 0.95, band * 0.10 + glowz * 0.26) * (1.0 - pool);
	col = mix(col, side, za / max(za + al * (1.0 - za), 0.001));
	al = max(al, za);
	col = mix(col, vec3(0.045, 0.020, 0.085), dark);
	al = mix(al, max(al, 0.90), dark);
	al = max(al, rimd * 0.8);
	ALBEDO = col;
	EMISSION = side * (edge * 0.55 + glowz * 0.05) + water * glow * (glow > 0.5 ? 0.15 + crack * 1.25 + rim * 0.35 : 0.25 + crest * 0.9 + rim * 0.5) * pool * (1.0 - dark) + vec3(0.42, 0.16, 0.95) * rimd * 0.9;
	ROUGHNESS = mix(0.95, 0.12, pool * (1.0 - dark));
	SPECULAR = mix(0.1, 0.55, pool);
	NORMAL_MAP = vec3(0.5 + (a - 0.5) * 0.55 * pool, 0.5 + (b - 0.5) * 0.55 * pool, 1.0);
	NORMAL_MAP_DEPTH = 0.8;
	ALPHA = al * (1.0 - smoothstep(6.0, 9.0, out_d));
}
"

var map: ArenaMap
var pid := "pebble"
var floor_m: ShaderMaterial
var mask: Image
var mask_t: ImageTexture
var covers := {}                     # cell -> Node3D
var shaking: Array = []              # [node, s left]
var growing: Array = []              # [node, s so far]
static var _crates := {}


func build(id: String, m: ArenaMap, n: int) -> void:
	pid = id
	map = m
	var k: Array = LOOK.get(id, LOOK["pebble"])
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 131 + m.plan * 17 + 5
	ExploreShaders.ensure_globals()
	var half := Vector2(ArenaMap.W, ArenaMap.H) * ArenaMap.TILE * 0.5
	# the ground's pools, shadows and lines
	mask = Image.create(ArenaMap.W * 4, ArenaMap.H * 4, false, Image.FORMAT_RGB8)
	_paint()
	mask_t = ImageTexture.create_from_image(mask)
	floor_m = ShaderMaterial.new()
	floor_m.shader = ShaderStore.of(FLOOR)
	floor_m.set_shader_parameter("mask", mask_t)
	floor_m.set_shader_parameter("noise3", Looks.noise3())
	floor_m.set_shader_parameter("size", half * 2.0)
	floor_m.set_shader_parameter("deep", Color(str(k[3])))
	floor_m.set_shader_parameter("light", Color(str(k[4])))
	floor_m.set_shader_parameter("line", Color("#e9dcb8"))
	floor_m.set_shader_parameter("zone", ArenaMap.ZONE * ArenaMap.TILE)
	floor_m.set_shader_parameter("glow", k[5])
	floor_m.set_shader_parameter("flow", k[6])
	var pm := PlaneMesh.new()
	pm.size = half * 2.0 + Vector2(18, 18)
	var fl := MeshInstance3D.new()
	fl.mesh = pm
	fl.material_override = floor_m
	fl.position.y = 0.02
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fl)
	# rocks: nobody and nothing gets through; stones all around
	var rock := Color(str(k[0]))
	var moss := RockKit.moss_of(id)
	var mat := RockKit.material(rock, moss[0], float(moss[1]) * 0.6) if id != "sun" else RockKit.material(rock, Color("#ff7a18"), 0.12)
	var spots := [[], [], [], []]
	for y in ArenaMap.H:
		for x in ArenaMap.W:
			var c := Vector2i(x, y)
			var p := ArenaMap.middle(c)
			match m.at(c):
				ArenaMap.WALL:
					var s := rng.randf_range(0.90, 1.0)
					var b := Basis(Vector3.UP, rng.randi_range(0, 3) * PI * 0.5 + rng.randf_range(-0.25, 0.25)).scaled(Vector3(s, s * rng.randf_range(1.25, 1.5), s))
					(spots[rng.randi() % 4] as Array).append(Transform3D(b, Vector3(p.x, -0.12, p.y)))
					if rng.randf() < 0.6:
						var t := rng.randf_range(0.35, 0.5)
						var off := Vector2.from_angle(rng.randf() * TAU) * 0.55
						(spots[rng.randi() % 4] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(t, t, t)), Vector3(p.x + off.x, -0.05, p.y + off.y)))
				ArenaMap.COVER:
					_crate(c, rng, false)
	var round_it := 2.0 * (half.x + half.y) * 2.0
	var at := 0.0
	while at < round_it:
		var q := _border(at, half)
		var far := rng.randf_range(0.9, 1.9)
		var s2 := rng.randf_range(0.45, 1.05)
		var p2: Vector2 = (q[0] as Vector2) + (q[1] as Vector2) * far
		(spots[rng.randi() % 4] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2 * rng.randf_range(0.7, 1.15), s2)), Vector3(p2.x, -0.1, p2.y)))
		at += s2 * 1.25 + rng.randf_range(0.0, 1.5)
	for i in 4:
		_many(WorldProps.boulder_mesh(i * 3 + 1), spots[i], mat)
	_grass(rng, k)


func _border(at: float, half: Vector2) -> Array:
	var l := [half.x * 2.0, half.y * 2.0, half.x * 2.0, half.y * 2.0]
	var i := 0
	while i < 3 and at > float(l[i]):
		at -= float(l[i])
		i += 1
	match i:
		0:
			return [Vector2(-half.x + at, -half.y), Vector2(0, -1)]
		1:
			return [Vector2(half.x, -half.y + at), Vector2(1, 0)]
		2:
			return [Vector2(half.x - at, half.y), Vector2(0, 1)]
	return [Vector2(-half.x, half.y - at), Vector2(-1, 0)]


func _many(mesh: Mesh, at: Array, mat: Material) -> void:
	if at.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)


func _paint() -> void:
	for y in ArenaMap.H:
		for x in ArenaMap.W:
			var k := map.at(Vector2i(x, y))
			var c := Color(1.0 if k == ArenaMap.POOL else 0.0, 1.0 if k == ArenaMap.BUSH else 0.0, 1.0 if k in [ArenaMap.WALL, ArenaMap.COVER] else 0.0)
			mask.fill_rect(Rect2i(x * 4, y * 4, 4, 4), c)
	# (soft corners)
	mask.resize(ArenaMap.W * 2, ArenaMap.H * 2, Image.INTERPOLATE_BILINEAR)
	mask.resize(ArenaMap.W * 4, ArenaMap.H * 4, Image.INTERPOLATE_CUBIC)


## Tall grass (reeds, needles ... in the planet's colours) on every bush tile
func _grass(rng: RandomNumberGenerator, k: Array) -> void:
	var down := Vector3(0, -4000, 0)
	var conf: Dictionary = Meadow.KIND.get(pid, {})
	var mat := ExploreShaders.material("grass", {"height": TALL, "width": 0.030, "reach": 400.0, "thin_a": 200.0, "thin_b": 300.0, "centre": down,
		"glow": Color(conf.get("glow", Color.BLACK)) * float(conf.get("glow_e", 0.0)) * 0.5})
	var deep := Color(str(k[1])).srgb_to_linear()
	var light := Color(str(k[2])).srgb_to_linear()
	var bufs := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for y in ArenaMap.H:
		for x in ArenaMap.W:
			if map.at(Vector2i(x, y)) != ArenaMap.BUSH:
				continue
			var m := ArenaMap.middle(Vector2i(x, y))
			for i in 9:
				var p := m + Vector2((i % 3 - 1) * 0.5, (i / 3 - 1) * 0.5) + Vector2(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.16, 0.16))
				var a := rng.randf() * TAU
				var s := 0.92
				var c := deep.lerp(light, rng.randf_range(0.05, 0.95))
				var b: PackedFloat32Array = bufs[i % 3]
				b.append_array(PackedFloat32Array([cos(a) * s, 0, sin(a) * s, p.x, 0, 1, 0, 0.0, -sin(a) * s, 0, cos(a) * s, p.y, c.r, c.g, c.b, rng.randf_range(0.78, 1.15)]))
				bufs[i % 3] = b
	for i in 3:
		var buf: PackedFloat32Array = bufs[i]
		if buf.is_empty():
			continue
		var tm := Meadow.tuft_mesh(rng, 20, 4)
		tm.surface_set_material(0, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = tm
		mm.instance_count = buf.size() / 16
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# ------------------------------------------------------------------ crates
## A heavy crate: boards, a frame of iron, bolts
static func crate_mesh() -> ArrayMesh:
	if _crates.has("mesh"):
		return _crates["mesh"]
	var out := ArrayMesh.new()
	var w := 1.18
	var h := 1.06
	for part in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if part == 0:
			for i in 4:                     # boards, a little apart
				st.append_from(CMesh.box(Vector3(w - 0.10, h / 4.0 - 0.022, w - 0.10)), 0, Transform3D(Basis.IDENTITY, Vector3(0, h * (i + 0.5) / 4.0, 0)))
			st.append_from(CMesh.box(Vector3(w - 0.16, h - 0.04, w - 0.16)), 0, Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)))
		else:
			var t := 0.11
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					st.append_from(CMesh.box(Vector3(t, h, t)), 0, Transform3D(Basis.IDENTITY, Vector3(sx * (w - t) * 0.5, h * 0.5, sz * (w - t) * 0.5)))
				for y: float in [t * 0.5, h - t * 0.5]:
					st.append_from(CMesh.box(Vector3(w, t, t)), 0, Transform3D(Basis.IDENTITY, Vector3(0, y, sx * (w - t) * 0.5)))
					st.append_from(CMesh.box(Vector3(t, t, w)), 0, Transform3D(Basis.IDENTITY, Vector3(sx * (w - t) * 0.5, y, 0)))
				# a brace across every side
				var l := Vector2(w - t, h - t).length()
				st.append_from(CMesh.box(Vector3(l, 0.07, 0.05)), 0, Transform3D(Basis(Vector3.BACK, atan2(h - t, w - t) * sx), Vector3(0, h * 0.5, sx * (w * 0.5 - 0.035))))
				st.append_from(CMesh.box(Vector3(0.05, 0.07, l)), 0, Transform3D(Basis(Vector3.RIGHT, atan2(h - t, w - t) * sx), Vector3(sx * (w * 0.5 - 0.035), h * 0.5, 0)))
			# the lid's cross
			st.append_from(CMesh.box(Vector3(w, 0.05, 0.10)), 0, Transform3D(Basis.IDENTITY, Vector3(0, h - 0.01, 0)))
			st.append_from(CMesh.box(Vector3(0.10, 0.05, w)), 0, Transform3D(Basis.IDENTITY, Vector3(0, h - 0.012, 0)))
		st.commit(out)
	_crates["mesh"] = out
	return out


func _mats(scrap: bool) -> Array:
	var key := "scrap" if scrap else pid
	if not _crates.has(key):
		var c := Color("#8a6a48") if scrap else Color(str(LOOK.get(pid, LOOK["pebble"])[7]))
		var iron := pid in ["ferrum", "voltara", "glacia"] and not scrap
		var a := StandardMaterial3D.new()
		a.albedo_color = c.lightened(0.10)
		a.albedo_texture = Looks.tex("bark_a") if not iron else Looks.tex("cliff_c")
		a.uv1_triplanar = true
		a.uv1_scale = Vector3(0.55, 2.2, 0.55) if not iron else Vector3(0.4, 0.4, 0.4)
		a.roughness = 0.85 if not iron else 0.5
		a.metallic = 0.0 if not iron else 0.45
		var b := StandardMaterial3D.new()
		b.albedo_color = Color("#3c3a38") if not scrap else Color("#7a4526")
		b.albedo_texture = Looks.tex("cliff_c")
		b.uv1_triplanar = true
		b.uv1_scale = Vector3(0.5, 0.5, 0.5)
		b.roughness = 0.48
		b.metallic = 0.6
		_crates[key] = [a, b]
	return _crates[key]


func _crate(c: Vector2i, rng: RandomNumberGenerator, scrap: bool) -> void:
	var p := ArenaMap.middle(c)
	var n := Node3D.new()
	n.position = Vector3(p.x, 0.0, p.y)
	var mi := MeshInstance3D.new()
	mi.mesh = crate_mesh()
	var ms := _mats(scrap)
	mi.set_surface_override_material(0, ms[0])
	mi.set_surface_override_material(1, ms[1])
	mi.rotation.y = rng.randi_range(0, 3) * PI * 0.5 + rng.randf_range(-0.10, 0.10)
	mi.scale = Vector3(1.08, rng.randf_range(0.95, 1.12), 1.08)
	n.add_child(mi)
	if not scrap and rng.randf() < 0.35:          # a smaller one on top
		var up := MeshInstance3D.new()
		up.mesh = crate_mesh()
		up.set_surface_override_material(0, ms[0])
		up.set_surface_override_material(1, ms[1])
		up.scale = Vector3.ONE * 0.5
		up.position = Vector3(rng.randf_range(-0.2, 0.2), 1.06 * mi.scale.y, rng.randf_range(-0.2, 0.2))
		up.rotation.y = rng.randf() * TAU
		n.add_child(up)
	add_child(n)
	covers[c] = n


func chipped(c: Vector2i) -> void:
	if covers.has(c):
		shaking.append([covers[c], 0.25])


func broken(c: Vector2i) -> void:
	if covers.has(c):
		(covers[c] as Node3D).queue_free()
		covers.erase(c)
	_repaint()


## A wall of scrap shoots out of the ground
func raised(c: Vector2i) -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	_crate(c, r, true)
	growing.append([covers[c], 0.0])
	(covers[c] as Node3D).scale = Vector3(1, 0.05, 1)
	_repaint()


func _repaint() -> void:
	_paint()
	mask_t.update(mask)


## A veil and a cloud of spores (they only come with the fight)
static func samples(into: Node3D) -> void:
	for shader: String in [ArenaView.VEIL, ArenaView.CLOUD]:
		var mi := MeshInstance3D.new()
		mi.mesh = CMesh.ball(1.0, 8, 4)
		var m := ShaderMaterial.new()
		m.shader = ShaderStore.of(shader)
		m.set_shader_parameter("noise3", Looks.noise3())
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(mi)
		mi.scale = Vector3.ONE * 0.05
	var ring := MeshInstance3D.new()          # (the ring under your creature)
	ring.mesh = TorusMesh.new()
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = UI.GOLD
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(ring)
	ring.scale = Vector3.ONE * 0.05


## One small piece of everything there is in an arena, for a few pictures where the camera looks but where
## the ground hides it: the graphics driver prepares it while you choose your team, not when the fight begins
func warm(into: Node) -> void:
	var box := Node3D.new()
	into.add_child(box)
	var x := 0.0
	var all: Array = find_children("*", "GeometryInstance3D", true, false)
	samples(box)
	var seen := {}
	for n: GeometryInstance3D in all:
		var copy: GeometryInstance3D = null
		if n is MultiMeshInstance3D:
			var was := (n as MultiMeshInstance3D).multimesh
			var key := [was.mesh, n.material_override]
			if seen.has(key):
				continue
			seen[key] = true
			var mm := MultiMesh.new()
			mm.transform_format = was.transform_format
			mm.use_colors = was.use_colors
			mm.use_custom_data = was.use_custom_data
			mm.mesh = was.mesh
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			copy = MultiMeshInstance3D.new()
			(copy as MultiMeshInstance3D).multimesh = mm
		elif n is MeshInstance3D and seen.size() < 40:
			var m2 := n as MeshInstance3D
			var key2 := [m2.mesh, n.material_override, m2.get_surface_override_material(0) if m2.get_surface_override_material_count() > 0 else null]
			if seen.has(key2):
				continue
			seen[key2] = true
			copy = MeshInstance3D.new()
			(copy as MeshInstance3D).mesh = m2.mesh
			for i in m2.get_surface_override_material_count():
				(copy as MeshInstance3D).set_surface_override_material(i, m2.get_surface_override_material(i))
		if copy == null:
			continue
		copy.material_override = n.material_override
		copy.cast_shadow = n.cast_shadow
		box.add_child(copy)
		copy.scale = Vector3.ONE * 0.02
		copy.position = Vector3(fmod(x, 6.0) - 3.0, 0.0, floorf(x / 6.0) * 0.3)
		x += 0.3
	box.position = Vector3(0, -1.6, 0)
	get_tree().create_timer(1.2).timeout.connect(box.queue_free)


## 1 = the places where the teams begin are marked on the ground, 0 = the fight is on
func set_prep(k: float) -> void:
	floor_m.set_shader_parameter("prep", k)


func set_light(r: float) -> void:
	floor_m.set_shader_parameter("lit", r)


func _process(delta: float) -> void:
	for s: Array in shaking:
		s[1] -= delta
		if is_instance_valid(s[0]):
			var n: Node3D = s[0]
			var k := maxf(0.0, float(s[1])) * 0.35
			n.rotation = Vector3(randf_range(-k, k), 0.0, randf_range(-k, k))
	shaking = shaking.filter(func(s: Array) -> bool: return float(s[1]) > 0.0 and is_instance_valid(s[0]))
	for g: Array in growing:
		g[1] += delta
		if is_instance_valid(g[0]):
			var k := minf(1.0, float(g[1]) / 0.18)
			(g[0] as Node3D).scale.y = maxf(0.05, k * (1.0 + 0.25 * sin(k * PI)))
	growing = growing.filter(func(g: Array) -> bool: return float(g[1]) < 0.18 and is_instance_valid(g[0]))
