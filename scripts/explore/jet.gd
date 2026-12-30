class_name Jet
extends RefCounted
## (Dec 24) The flame of an engine: a thin, hot core with shock rings and a soft, trembling cloak.
## Points along -Y; length 1 (scale it).

const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform vec4 hot : source_color = vec4(1.0, 0.92, 0.75, 1.0);
uniform vec4 cool : source_color = vec4(1.0, 0.42, 0.10, 1.0);
uniform float power = 1.0;
varying vec3 lp;
void vertex() {
	float k = clamp(-VERTEX.y, 0.0, 1.0);
	float w = texture(noise3, vec3(VERTEX.xz * 1.7, VERTEX.y * 0.7 + TIME * 3.1)).r - 0.5;
	VERTEX.xz *= 1.0 + w * 1.1 * k;
	VERTEX.y *= 0.9 + 0.2 * texture(noise3, vec3(0.3, TIME * 2.3, 0.1)).r;
	lp = VERTEX;
}
void fragment() {
	float k = clamp(-lp.y, 0.0, 1.0);
	float f = pow(abs(dot(normalize(NORMAL), VIEW)), 1.6);
	float n = texture(noise3, vec3(lp.x * 2.0, lp.y * 1.1 + TIME * 2.6, lp.z * 2.0)).r;
	float body = f * (1.0 - smoothstep(0.25, 1.0, k + (n - 0.5) * 0.5));
	float rings = pow(0.5 + 0.5 * cos(k * 38.0), 6.0) * (1.0 - smoothstep(0.0, 0.55, k)) * f;
	vec3 c = mix(hot.rgb, cool.rgb, smoothstep(0.0, 0.5, k + (1.0 - f) * 0.35));
	ALBEDO = c * (0.75 + body * 0.75 + rings * 0.9);
	ALPHA = clamp(body * 1.15 + rings, 0.0, 1.0) * power;
}
"
static var _sh: Shader


## r = radius of the nozzle
static func make(r: float, length: float, hot := Color(1.0, 0.92, 0.75), cool := Color(1.0, 0.42, 0.10)) -> MeshInstance3D:
	if _sh == null:
		_sh = ShaderStore.of(CODE)
	var m := ShaderMaterial.new()
	m.shader = _sh
	m.set_shader_parameter("noise3", Looks.noise3())
	m.set_shader_parameter("hot", hot)
	m.set_shader_parameter("cool", cool)
	var k := Suit.Kit.new()
	for q: float in [1.0, 0.62, 0.34]:
		var prof := []
		for i in 13:
			var t := i / 12.0
			prof.append(Vector2(maxf(0.002, r * q * (1.0 + 0.30 * sin(t * PI * 0.8)) * (1.0 - pow(t, 2.4))), -t * (0.65 + 0.35 * q)))
		k.add(Suit.turned(prof, 18), Color.WHITE, 0.0)
	var n := MeshInstance3D.new()
	n.mesh = k.mesh()
	n.material_override = m
	n.scale = Vector3(1, length, 1)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 1.0
	return n
