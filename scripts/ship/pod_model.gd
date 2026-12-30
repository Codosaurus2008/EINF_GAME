class_name PodModel
extends RefCounted
## (Dec 24) The flight pod of a new creature: thruster and legs, a ring with lamps and little tanks,
## a glass hull and a lid with a lamp. The same pod is built on the planet (piece by piece, a hammer
## blow each) and cracked open on the ship. Always made to measure: r = radius, h = height of the glass.

const FLOOR := 0.68

const GLASS := "shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque, shadows_disabled;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float crack = 0.0;
uniform vec3 at0 = vec3(0.0); uniform vec3 at1 = vec3(0.0); uniform vec3 at2 = vec3(0.0); uniform vec3 at3 = vec3(0.0); uniform vec3 at4 = vec3(0.0);
uniform vec4 inner : source_color = vec4(1.0, 0.72, 0.42, 1.0);
uniform float light = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float nv = abs(dot(normalize(NORMAL), VIEW));
	float fr = pow(1.0 - nv, 2.2);
	vec2 u = vec2(atan(lp.z, lp.x) * 0.32, lp.y * 0.55);
	float c = texture(cells, u * 0.9).r; float c2 = texture(cells, u * 2.3 + 0.3).r;
	float near = 9.0;
	if (crack > 0.5) { near = min(near, distance(lp, at0)); }
	if (crack > 1.5) { near = min(near, distance(lp, at1)); }
	if (crack > 2.5) { near = min(near, distance(lp, at2)); }
	if (crack > 3.5) { near = min(near, distance(lp, at3)); }
	if (crack > 4.5) { near = min(near, distance(lp, at4)); }
	float re = 0.22 + 0.13 * crack;
	float in1 = smoothstep(re, re * 0.35, near);
	float ln = (1.0 - smoothstep(0.0, 0.035, c)) * in1 + (1.0 - smoothstep(0.0, 0.05, c2)) * smoothstep(re * 0.6, re * 0.1, near);
	ln = clamp(ln, 0.0, 1.0);
	float fro = texture(noise3, lp * 0.9).r;
	float frost = smoothstep(0.46, 0.80, fro + smoothstep(0.35, 0.0, UV.y) * 0.25 + smoothstep(0.65, 1.0, UV.y) * 0.25) * (1.0 - crack * 0.10);
	vec3 col = mix(vec3(0.50, 0.60, 0.56), vec3(0.90, 0.92, 0.86), max(frost, ln));
	ALBEDO = col;
	ALPHA = clamp(0.10 + fr * 0.55 + frost * 0.34 + ln * 0.85, 0.0, 0.96);
	EMISSION = inner.rgb * (light * (0.10 + fr * 0.8) + ln * (0.35 + light * 2.4));
	ROUGHNESS = 0.08 + frost * 0.5; SPECULAR = 0.7;
}
"
static var _cells: Texture2D


static func glass_mat(col: Color) -> ShaderMaterial:
	if _cells == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_CELLULAR
		fn.frequency = 0.040
		fn.fractal_type = FastNoiseLite.FRACTAL_NONE
		fn.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		var im := fn.get_seamless_image(256, 256, false, false, 0.12)
		im.generate_mipmaps()
		_cells = ImageTexture.create_from_image(im)
	var m := Cockpit._sm(GLASS)
	m.set_shader_parameter("cells", _cells)
	m.set_shader_parameter("inner", col)
	return m


static func _mi(k: Suit.Kit) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = k.mesh()
	var m := Suit.make_mat()
	m.set_shader_parameter("wsize", 1.4)
	n.material_override = m
	return n


## [base, ring, glass hull, lid]
static func parts(r: float, h: float, col := Color("#e8b078")) -> Array:
	var W := Suit.HARD
	var O := Suit.ORANGE
	var D := Suit.DARK
	var G := Suit.GREY
	var base := Suit.Kit.new()
	base.add(Suit.turned([Vector2(r * 0.96, 0.44), Vector2(r * 1.02, 0.40), Vector2(r * 1.0, 0.30), Vector2(r * 0.72, 0.18), Vector2(r * 0.46, 0.14), Vector2(r * 0.40, 0.10)], 40), W, Suit.SHELL)
	base.add(Suit.turned([Vector2(r * 0.22, 0.20), Vector2(r * 0.28, 0.12), Vector2(r * 0.46, -0.02), Vector2(r * 0.50, -0.06), Vector2(r * 0.44, -0.05), Vector2(r * 0.22, 0.12)], 32), G, Suit.METAL)
	for i in 5:
		base.add(CMesh.ring(r * (0.27 + i * 0.04), r * (0.30 + i * 0.04), 30), D, Suit.METAL, Suit.at(Vector3(0, 0.11 - i * 0.03, 0)))
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var o := Vector3(cos(a), 0, sin(a))
		base.add(Suit.hose([o * r * 0.86 + Vector3(0, 0.34, 0), o * r * 1.22 + Vector3(0, 0.22, 0), o * r * 1.34 + Vector3(0, -0.02, 0)], 0.045, 10), G, Suit.METAL)
		base.add(Suit.turned([Vector2(0.001, 0.05), Vector2(0.10, 0.03), Vector2(0.15, 0.0), Vector2(0.15, -0.02)], 18), D, Suit.RUBBER, Suit.at(o * r * 1.34 + Vector3(0, -0.03, 0)))
	var ring := Suit.Kit.new()
	ring.add(Suit.turned([Vector2(r * 1.0, 0.68), Vector2(r * 1.10, 0.66), Vector2(r * 1.13, 0.60), Vector2(r * 1.13, 0.50), Vector2(r * 1.10, 0.44), Vector2(r * 1.0, 0.42)], 44), W, Suit.SHELL)
	ring.add(Suit.turned([Vector2(r * 1.135, 0.575), Vector2(r * 1.145, 0.57), Vector2(r * 1.145, 0.53), Vector2(r * 1.135, 0.525)], 44), O, Suit.SHELL)
	ring.add(Suit.turned([Vector2(0.001, 0.682), Vector2(r * 0.98, 0.68), Vector2(r * 1.0, 0.64)], 40), D, Suit.RUBBER)
	for i in 14:
		var a2 := TAU * i / 14.0
		ring.add(Suit.ball(0.024, 10, 6), Color("#c2923a") if i % 2 == 0 else Color("#b03a2c"), Suit.PLASTIC, Suit.at(Vector3(cos(a2) * r * 1.13, 0.625, sin(a2) * r * 1.13)))
	for i in 4:
		var a3 := TAU * i / 4.0 + 0.4
		var p := Vector3(cos(a3), 0, sin(a3)) * (r * 1.13 + 0.07)
		ring.add(Suit.turned([Vector2(0.001, 0.17), Vector2(0.05, 0.15), Vector2(0.075, 0.09), Vector2(0.075, -0.09), Vector2(0.05, -0.15), Vector2(0.001, -0.17)], 16), [Retro.ORANGE, Retro.SLATE][i % 2], Suit.SHELL, Suit.at(p + Vector3(0, 0.55, 0)))
		ring.add(Suit.hose([p + Vector3(0, 0.71, 0), p * 0.98 + Vector3(0, 0.78, 0), p * 0.86 + Vector3(0, 0.70, 0)], 0.014, 6), D, Suit.RUBBER)
	var hull := MeshInstance3D.new()
	var prof := []
	for i in 15:
		var t := float(i) / 14.0
		prof.append(Vector2(r * (1.0 + 0.055 * sin(t * PI)), h * (1.0 - t)))
	hull.mesh = _uv(Suit.turned(prof, 56), h)
	hull.material_override = glass_mat(col)
	hull.position.y = FLOOR
	hull.layers = 2           # (the lamp inside doesn't light the glass itself)
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lid := Suit.Kit.new()
	lid.add(Suit.turned([Vector2(0.001, 0.34), Vector2(r * 0.30, 0.33), Vector2(r * 0.62, 0.27), Vector2(r * 0.90, 0.14), Vector2(r * 1.05, 0.02), Vector2(r * 1.06, -0.05), Vector2(r * 1.0, -0.07)], 44), W, Suit.SHELL)
	lid.add(Suit.turned([Vector2(r * 1.052, 0.045), Vector2(r * 1.075, 0.02), Vector2(r * 1.075, -0.02), Vector2(r * 1.062, -0.04)], 44), O, Suit.SHELL)
	for i in 3:
		var a4 := TAU * i / 3.0
		lid.add(Suit.hose([Vector3(cos(a4) * r * 0.98, 0.09, sin(a4) * r * 0.98), Vector3(cos(a4) * r * 0.62, 0.30, sin(a4) * r * 0.62), Vector3(cos(a4) * r * 0.2, 0.37, sin(a4) * r * 0.2)], 0.022, 8), G, Suit.METAL)
	lid.add(CMesh.ring(0.085, 0.125, 24), Suit.GOLD, Suit.METAL, Suit.at(Vector3(0, 0.42, 0), Vector3(PI * 0.5, 0, 0)))
	lid.add(Suit.ball(0.05, 12, 8), Color("#c03a26"), Suit.GLOW, Suit.at(Vector3(r * 0.45, 0.33, 0)))
	var ln := _mi(lid)
	ln.position.y = FLOOR + h + 0.05
	return [_mi(base), _mi(ring), hull, ln]


static func _uv(m: ArrayMesh, h: float) -> ArrayMesh:
	var a := Geo.arrays(m, 0)
	var uv := PackedVector2Array()
	for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
		uv.append(Vector2(0, p.y / h))
	a[Mesh.ARRAY_TEX_UV] = uv
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return Geo.keep(o, a)
