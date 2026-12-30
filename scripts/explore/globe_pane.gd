class_name GlobePane
extends MeshInstance3D
## (Dec 24) The whole planet seen from the capsule, high above the ground: a disc that stands where the
## planet is. The beautiful globe of the galaxy map is expensive to compute (and here it fills the whole
## window), so it is painted once, from the right side of the sun, and only shown after that.

const SHOW := "shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D tex : filter_linear, repeat_disable;
uniform float fade = 0.0;
void fragment() {
	vec4 o = textureLod(tex, UV, 0.0);
	vec3 s = o.rgb / max(o.a, 0.004);
	ALBEDO = mix(pow((s + 0.055) / 1.055, vec3(2.4)), s / 12.92, lessThan(s, vec3(0.04045)));
	ALPHA = o.a * fade;
}"

var vp: SubViewport
var globe: ShaderMaterial
var mat: ShaderMaterial
var painted := false


func setup(pid: String, px := 1280) -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var g := Cosmos.globe3d(pid)
	globe = g.material_override
	globe.set_shader_parameter("fade", 1.0)
	vp.add_child(g)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	c.size = 3.0
	c.near = 0.1
	c.far = 10.0
	c.position.z = 2.0
	vp.add_child(c)
	c.make_current()
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 3.0)
	mesh = q
	mat = ShaderMaterial.new()
	mat.shader = ShaderStore.of(SHOW)
	mat.set_shader_parameter("tex", vp.get_texture())
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## light = where the sun is: x right, y down, z towards you
func paint(light: Vector3) -> void:
	painted = true
	globe.set_shader_parameter("light", light)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Painted and prepared while the capsule still stands on the ground (no picture of the flight waits)
func warm(p: Vector3, x: Vector3, sun: Vector3) -> void:
	var z := p.normalized()
	x = (x - z * x.dot(z)).normalized()
	var y := z.cross(x)
	paint(Vector3(sun.dot(x), -sun.dot(y), sun.dot(z)))
	global_transform = Transform3D(Basis(x * 0.01, y * 0.01, z * 0.01), p)
	mat.set_shader_parameter("fade", 0.004)
	visible = true


## Shows the planet (radius r with its clouds) to an eye at c; x = which way is right on the disc
func put(c: Vector3, r: float, x: Vector3, fade: float, sun: Vector3) -> void:
	var dist := c.length()
	visible = fade > 0.001 and dist > r * 1.02
	if not visible:
		return
	var to := -c / dist
	var q := maxf(4.0, dist - r * 1.02)
	var rr := q * tan(asin(minf(r / dist, 0.98)))
	var z := -to
	x = (x - z * x.dot(z)).normalized()
	var y := z.cross(x)
	if not painted:
		paint(Vector3(sun.dot(x), -sun.dot(y), sun.dot(z)))
	global_transform = Transform3D(Basis(x * rr, y * rr, z), c + to * q)
	mat.set_shader_parameter("fade", fade)
