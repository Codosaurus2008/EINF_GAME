class_name StormAir
extends MeshInstance3D
## (Dec 26) The air of a disaster as a real part of the landscape: blowing snow, burning ash, sand, storm
## cloud or spore fog that lies on the ground of the WHOLE planet and is bounded by a height. Side 1:
## everything above the level is full of it (only a deep hollow lies below - you see the storm race
## over you like a lid). Side -1: everything below the level is full of it (only high ground looks out).
##
## It is one quad in front of the camera. For every pixel the shader walks from the eye to the thing you
## see there (the depth picture) and adds up the clouds on the way: rocks, trees and hills stand IN it,
## near things show, far things vanish, and nothing has to be built while the game runs. The clouds are
## carried by the wind (the same one that bends the grass and pushes you). The storm comes over the
## horizon as a wall, runs over the land and moves on: front = how far it has got (m along the ground).

const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float r0 = 80.0;
uniform float planet_r = 80.0;
uniform float side = 1.0;
uniform float soft = 1.2;
uniform float thick = 26.0;
uniform float dens = 0.12;
uniform float amount = 1.0;
uniform vec3 off1 = vec3(0.0);
uniform vec3 off2 = vec3(0.0);
uniform vec3 from_d = vec3(1.0, 0.0, 0.0);
uniform float front = 0.0;
uniform float tail = -99.0;
uniform vec4 c1 : source_color = vec4(1.0);
uniform vec4 c2 : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float day = 1.0;
uniform float ember = 0.0;
uniform float flash = 0.0;
uniform float near0 = 0.15;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}
void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
	vec4 vq = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.0, 1.0);
	vec3 dv = normalize(vq.xyz / vq.w);
	float seen = z > 0.000001 ? length(vp.xyz / vp.w) : 1e5;
	vec3 C = INV_VIEW_MATRIX[3].xyz;
	vec3 D = normalize(mat3(INV_VIEW_MATRIX) * dv);
	// where the line of sight can meet it at all
	float ta = near0;
	float tb = min(seen, 110.0);
	float b = dot(C, D);
	float rc = dot(C, C);
	float edge = r0 - side * soft * 2.2;
	float q = b * b - rc + edge * edge;
	if (side > 0.0) {
		if (rc < edge * edge) { ta = max(ta, -b + sqrt(max(q, 0.0))); }
		float hi = r0 + thick * 2.4;
		float q2 = b * b - rc + hi * hi;
		if (rc > hi * hi) {
			if (q2 < 0.0 || b > 0.0) { discard; }
			ta = max(ta, -b - sqrt(q2));
		}
		if (q2 > 0.0) { tb = min(tb, -b + sqrt(q2)); }
	} else {
		if (q < 0.0) { discard; }
		float s = sqrt(q);
		if (rc > edge * edge) { ta = max(ta, -b - s); }
		tb = min(tb, -b + s);
	}
	if (tb <= ta) { discard; }
	float L = tb - ta;
	// (the steps are short close to the eye and longer further out; every pixel starts a little shifted)
	float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 acc = vec3(0.0);
	float T = 1.0;
	float t0 = 0.0;
	float glow = 0.35 * pow(max(dot(D, sun_dir), 0.0), 6.0) * day;
	const int N = 12;
	for (int i = 0; i < N; i++) {
		float f1 = (float(i) + 1.0) / float(N);
		float t1 = L * f1 * f1;
		float dt = t1 - t0;
		vec3 p = C + D * (ta + t0 + dt * jit);
		t0 = t1;
		float r = length(p);
		vec3 n1 = texture(noise3, p * 0.02 - off1).rgb;
		vec3 n2 = texture(noise3, p * 0.07 - off2).rgb;
		float big = smoothstep(0.30, 0.70, n1.r);
		float h = (r - r0) * side + (n1.r * 0.6 + n2.g * 0.4 - 0.5) * soft * 3.0;
		float e = smoothstep(-soft * 0.6, soft, h);
		if (side > 0.0) { e *= exp(-max(h, 0.0) / thick); }
		float s = acos(clamp(dot(p / r, from_d), -1.0, 1.0)) * planet_r + (n1.g - 0.5) * 22.0 + (n2.b - 0.5) * 7.0;
		e *= smoothstep(front, front - 9.0, s) * smoothstep(tail, tail + 14.0, s);
		// gusts: thick billows and thin places between them, streaks right in front of you
		float gust = mix(0.30, 1.9, big * 0.65 + 0.35 * smoothstep(0.32, 0.68, n2.r));
		float d = e * gust * dens * amount * dt;
		float a = 1.0 - exp(-d);
		vec3 c = mix(c2.rgb, c1.rgb, clamp(0.15 + big * 0.55 + (n2.r - 0.35) * 0.9, 0.0, 1.0)) * (day + glow);
		c += vec3(1.0, 0.30, 0.05) * ember * smoothstep(0.56, 0.78, n2.b * 0.7 + n1.b * 0.3) * 0.75;
		c += vec3(0.70, 0.80, 1.0) * flash * smoothstep(0.40, 0.75, n1.b);
		acc += T * a * c;
		T *= 1.0 - a;
		if (T < 0.015) { break; }
	}
	float al = 1.0 - T;
	if (al < 0.004) { discard; }
	ALBEDO = acc / al;
	ALPHA = al;
}
"
const WRAP := 1.0                 # (the noise repeats after 1: the way the wind has carried it may too)

var mat: ShaderMaterial
var o1 := Vector3.ZERO
var o2 := Vector3.ZERO
var front := 0.0
var tail := -99.0
var level := 0.0                  # height of the boundary over the planet's zero level
var world: SphereWorld


static func make(w: SphereWorld, side: float, c1: Color, c2: Color, dens: float, soft := 1.2, thick := 26.0, ember := 0.0) -> StormAir:
	var n := StormAir.new()
	n.world = w
	n.mat = ShaderMaterial.new()
	n.mat.shader = ShaderStore.of(CODE)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	n.mesh = q
	n.material_override = n.mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3.ONE * -900.0, Vector3.ONE * 1800.0)
	n.mat.render_priority = 90
	for e: Array in [["noise3", Looks.noise3()], ["planet_r", w.radius], ["side", side], ["c1", c1], ["c2", c2], ["dens", dens], ["soft", soft], ["thick", thick], ["ember", ember]]:
		n.mat.set_shader_parameter(e[0], e[1])
	return n


func param(key: String, v: Variant) -> void:
	mat.set_shader_parameter(key, v)


## wind: which way and how fast it blows here (m/s, along the ground)
func blow(wind: Vector3, delta: float) -> void:
	o1 += wind * delta * 0.02
	o2 += wind * delta * 0.07 * 1.25
	o1 = Vector3(fposmod(o1.x, WRAP), fposmod(o1.y, WRAP), fposmod(o1.z, WRAP))
	o2 = Vector3(fposmod(o2.x, WRAP), fposmod(o2.y, WRAP), fposmod(o2.z, WRAP))
	param("off1", o1)
	param("off2", o2)
	param("r0", world.radius + level)
	param("front", front)
	param("tail", tail)
	param("day", clampf(world.daylight, 0.10, 1.0))
	param("sun_dir", world.sun_dir)


## How deep in it a point is: 0 = clear air .. 1 = in the middle of it
func at(p: Vector3, side: float, from: Vector3) -> float:
	var h := (p.length() - world.radius - level) * side
	var s := acos(clampf(p.normalized().dot(from), -1.0, 1.0)) * world.radius
	return smoothstep(-0.7, 0.5, h) * smoothstep(front, front - 9.0, s) * smoothstep(tail, tail + 14.0, s)
