class_name Smoke
extends RefCounted
## (Dec 24) Clouds that look like clouds: torn, lit by the sun, thinning out from the edges - for the
## cloud a new creature steps out of, for dust behind a herd, for landings and thuds.

const CODE := "shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform vec4 col : source_color = vec4(0.9, 0.9, 0.95, 1.0);
uniform vec3 sun = vec3(0.3, 0.8, 0.4);
uniform float day = 1.0;
uniform float dense = 1.0;
uniform float cabin = 0.0;
uniform float rad = 100.0;
varying vec3 wp; varying flat float gr;
varying float age; varying flat float sd;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	sd = fract(dot(INSTANCE_CUSTOM.xzw, vec3(3.7, 5.1, 7.9)) + COLOR.r * 13.7);
	age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float a = sd * 6.2832 + age * (sd - 0.5) * 1.2;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * s;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = c + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y;
	wp = VERTEX;
	gr = rad * (0.6 + 0.8 * COLOR.g);
	NORMAL = INV_VIEW_MATRIX[2].xyz;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec3 q = vec3(p * 0.21 + sd * 3.1, sd * 5.0 + age * 0.10);
	float n = texture(noise3, q).r * 0.6 + texture(noise3, q * 2.7 + 0.3).g * 0.28 + texture(noise3, q * 6.3).b * 0.12;
	float nx = texture(noise3, q + vec3(0.03, 0.0, 0.0)).r - texture(noise3, q - vec3(0.03, 0.0, 0.0)).r;
	float ny = texture(noise3, q + vec3(0.0, 0.03, 0.0)).r - texture(noise3, q - vec3(0.0, 0.03, 0.0)).r;
	float d = smoothstep(1.0, 0.15, r + (0.5 - n) * 1.25);
	d *= smoothstep(age * 0.95 - 0.25, age * 0.95 + 0.20, n + 0.30 * (1.0 - r));
	d *= smoothstep(0.0, 0.10, age + 0.02) * (1.0 - smoothstep(0.55, 1.0, age));
	vec3 v = normalize(vec3(p.x - nx * 5.0, -p.y - ny * 5.0, 0.75));
	float a = sd * 6.2832 + age * (sd - 0.5) * 1.2;
	v.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xy;
	float l = dot(v, normalize((VIEW_MATRIX * vec4(sun, 0.0)).xyz)) * 0.5 + 0.5;
	ALBEDO = col.rgb * mix(vec3(0.42, 0.46, 0.58), vec3(1.10, 1.05, 0.98), l * l) * day;
	// nothing drifts into the closed cabin
	ALPHA = clamp(d * dense, 0.0, 1.0) * col.a * mix(1.0, smoothstep(2.4, 4.2, length(VERTEX)), cabin);
	// thins out where it touches the ground (no straight line where the cloud meets the land)
	ALPHA *= smoothstep(-0.05, 0.55, length(wp) - gr);
}
"
static var _sh: Shader
static var _quad: QuadMesh
static var _mats := {}
static var _cabin := 0.0


## You sit in the closed capsule (true) or not
static func set_cabin(on: bool) -> void:
	_cabin = 1.0 if on else 0.0
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("cabin", _cabin)


static func dust_color(pid: String) -> Color:
	return {"pebble": Color("#a49788"), "glacia": Color("#e8f0f6"), "mycelia": Color("#a88ab0"), "aquora": Color("#d8cba8"), "verdis": Color("#c0a878"),
		"ferrum": Color("#6a5048"), "voltara": Color("#7a789a"), "solara": Color("#dcb878")}.get(pid, Color("#b0a490"))


static func _mat(w: SphereWorld, col: Color, dense: float) -> ShaderMaterial:
	var key := "%s|%.2f" % [col.to_html(), dense]
	if not _mats.has(key):
		if _sh == null:
			_sh = ShaderStore.of(CODE)
		var m := ShaderMaterial.new()
		m.shader = _sh
		m.set_shader_parameter("noise3", Looks.noise3())
		m.set_shader_parameter("col", col)
		m.set_shader_parameter("dense", dense)
		_mats[key] = m
	var mt: ShaderMaterial = _mats[key]
	mt.set_shader_parameter("sun", w.sun_dir)
	mt.set_shader_parameter("rad", w.radius)
	mt.set_shader_parameter("cabin", _cabin)
	mt.set_shader_parameter("day", clampf(0.16 + 0.95 * w.daylight, 0.0, 1.05))
	return mt


## A cloud that bursts open and drifts apart. k = its size (about k metres), life in seconds
static func burst(w: SphereWorld, at: Vector3, k: float, col: Color, count := 16, life := 1.8, dense := 1.0) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	var u := at.normalized()
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.randomness = 0.4
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.30 * k
	p.direction = u
	p.spread = 88.0
	p.initial_velocity_min = 0.5 * k
	p.initial_velocity_max = 1.7 * k
	p.damping_min = 0.9 * k
	p.damping_max = 1.6 * k
	p.gravity = u * 0.35
	p.angle_max = 360.0
	p.scale_amount_min = 1.0 * k
	p.scale_amount_max = 2.1 * k
	var g := Gradient.new()
	# (red = a random number for its shape, green = how high the ground is here)
	var gh := clampf((w.floor_radius(at) / w.radius - 0.6) / 0.8, 0.0, 1.0)
	g.set_color(0, Color(0, gh, 0))
	g.set_color(1, Color(1, gh, 1))
	p.color_initial_ramp = g
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))
	c.add_point(Vector2(0.25, 0.85))
	c.add_point(Vector2(1.0, 1.25))
	p.scale_amount_curve = c
	p.mesh = _quad
	p.material_override = _mat(w, col, dense)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(p)
	p.global_position = at
	p.emitting = true
	w.get_tree().create_timer(life * 1.5 + 0.2).timeout.connect(p.queue_free)
