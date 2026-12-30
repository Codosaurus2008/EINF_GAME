class_name Breaker
extends MeshInstance3D
## (Dec 23) The tsunami you see: ONE breaking wave - a half tube of water, open towards the
## coast - that travels over the sea. The mesh is a strip along the wave front; its cross
## section is drawn once (a steep swell and a full curling barrel, blended) and only moved,
## raised and curled by the vertex shader. So there are no peaks of water anywhere: ripples run
## up the hollow face, the lip throws over, foam streams off the crest and boils at its foot.
## Far out it is a tall smooth swell; it curls as the sea gets shallow and falls apart into
## white water on the beach (from there on the flood simulation carries the water inland).

const SPAN := 84.0              # the strip reaches this far to both sides (m)
const ALONG := 168
const ROWS := 40

## Cross sections: x = ahead (+) / behind (-), y = up, both in wave heights. The same number of
## points: from the foot in front, up the hollow face, over the lip, down the long back.
const SWELL := [Vector2(2.6, -0.5), Vector2(1.7, -0.30), Vector2(1.05, -0.02), Vector2(0.66, 0.26), Vector2(0.40, 0.55), Vector2(0.22, 0.80),
	Vector2(0.08, 0.96), Vector2(-0.05, 1.02), Vector2(-0.22, 1.0), Vector2(-0.45, 0.93), Vector2(-0.8, 0.82), Vector2(-1.4, 0.66), Vector2(-2.3, 0.48), Vector2(-3.6, 0.30), Vector2(-5.4, 0.05)]
const BARREL := [Vector2(2.2, -0.5), Vector2(1.25, -0.40), Vector2(0.62, -0.22), Vector2(0.20, 0.06), Vector2(0.02, 0.40), Vector2(0.10, 0.72),
	Vector2(0.38, 0.93), Vector2(0.74, 0.88), Vector2(0.98, 0.62), Vector2(0.86, 0.95), Vector2(0.42, 1.09), Vector2(-0.25, 1.05), Vector2(-1.3, 0.76), Vector2(-3.0, 0.40), Vector2(-5.4, 0.05)]

const CODE := "shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_schlick_ggx, diffuse_lambert_wrap;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform sampler2D depth_map : filter_linear, repeat_enable;
uniform vec4 deep : source_color = vec4(0.02, 0.16, 0.26, 1.0);
uniform vec4 shallow : source_color = vec4(0.2, 0.75, 0.75, 1.0);
uniform vec3 origin = vec3(0.0, 1.0, 0.0);
uniform vec3 e1 = vec3(1.0, 0.0, 0.0);
uniform vec3 e2 = vec3(0.0, 0.0, 1.0);
uniform float water_r = 100.0;
uniform float front = 10.0;
uniform float azi = 0.0;
uniform float height = 6.0;
uniform float span = 84.0;
uniform float now = 0.0;
uniform float day = 1.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float ride = 0.0;            // you float in its way: there it stays a steep swell that lifts you
varying vec3 q;          // x: metres along the front, y: place on the profile 0..1, z: height 0..1
varying float curl;
varying float calm;      // 1 = whole wave, 0 = fallen apart
varying vec3 up_v;
varying vec3 wpos;
varying float px;        // how far ahead / behind the crest (wave heights)
float depth_at(vec3 d) {
	vec2 uv = vec2(atan(d.z, d.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / 3.14159265);
	return textureLod(depth_map, uv, 0.0).r * 24.0 - 4.0;
}
void vertex() {
	float th = front / water_r;
	float s0 = (UV.x - 0.5) * 2.0;
	float s = sign(s0) * (abs(s0) * 0.22 + 0.78 * s0 * s0) * span;       // finer pieces close to you
	float ring = max(sin(th) * water_r, 6.0);
	float ph = azi + clamp(s / ring, -3.14159, 3.14159);
	vec3 rad = e1 * cos(ph) + e2 * sin(ph);
	vec3 d0 = origin * cos(th) + rad * sin(th);
	float along = ph * ring;
	// the front is not a ruler: it bends and its height swells and sinks along the crest
	float n1 = textureLod(noise3, vec3(along * 0.0065, now * 0.006, 0.3), 0.0).r;
	float n2 = textureLod(noise3, vec3(along * 0.021, now * 0.02, 0.8), 0.0).g;
	float dep = depth_at(d0);
	float ends = 1.0 - smoothstep(0.72, 1.0, abs(UV.x - 0.5) * 2.0);
	float shoal = clamp(pow(10.0 / max(dep, 1.0), 0.25), 1.0, 1.35);
	calm = smoothstep(-0.6, 1.6, dep);
	float H = height * (0.72 + 0.62 * n1) * shoal * mix(0.22, 1.0, calm) * ends;
	// deep water: a steep smooth swell; near the coast it throws over - not everywhere at once
	curl = clamp(mix(0.25, 1.05, 1.0 - smoothstep(3.0, 13.0, dep)) + (n2 - 0.5) * 1.5, 0.0, 1.0) * mix(0.3, 1.0, calm);
	curl *= 1.0 - ride * (1.0 - smoothstep(10.0, 30.0, abs(s)));
	vec2 p = mix(VERTEX.xy, CUSTOM0.xy, curl);
	vec2 tg = normalize(mix(NORMAL.xy, CUSTOM0.zw, curl));
	// ripples sucked up the face, chop on the back
	float v = UV.y;
	float rp = sin(along * 1.9 + v * 14.0 - now * 5.0) * 0.4 + sin(along * 0.83 - v * 22.0 + now * 6.3) * 0.6 + sin(along * 3.7 + v * 35.0 - now * 8.0) * 0.25;
	float bump = rp * 0.013 * smoothstep(0.0, 0.12, v) * (1.0 - smoothstep(0.85, 1.0, v));
	bump += (textureLod(noise3, vec3(along * 0.06, p.x * 0.35, now * 0.05), 0.0).r - 0.5) * 0.16 * (1.0 - calm * 0.6);
	vec2 nn = vec2(tg.y, -tg.x);
	p += nn * bump;
	// the lip is torn, not cut with a ruler
	float tear = smoothstep(0.38, 0.5, v) * (1.0 - smoothstep(0.62, 0.8, v)) * curl;
	p += (vec2(textureLod(noise3, vec3(along * 0.12, now * 0.12, 0.15), 0.0).r, textureLod(noise3, vec3(along * 0.17, now * 0.15, 0.65), 0.0).g) - 0.5) * vec2(0.26, 0.15) * tear;
	float lead = p.x * H + (n1 - 0.5) * 9.0;
	float th2 = th + lead / water_r;
	vec3 d = origin * cos(th2) + rad * sin(th2);
	vec3 f = -origin * sin(th2) + rad * cos(th2);
	vec3 w = d * (water_r + p.y * H);
	wpos = w;
	q = vec3(along, v, p.y);
	px = p.x;
	VERTEX = w;
	// the slope of the ripples along the crest also bends the light
	float dr = cos(along * 1.9 + v * 14.0 - now * 5.0) * 0.76 + cos(along * 0.83 - v * 22.0 + now * 6.3) * 0.5;
	NORMAL = normalize(f * nn.x + d * nn.y - cross(d, f) * dr * 0.05);
	up_v = d;
}
void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) { n = -n; }
	float al = q.x;
	float v = q.y;
	float t = now;
	// ---- foam: the lip, lace running up the face, boiling water at the foot, streaks behind
	float a = texture(noise3, vec3(al * 0.10, v * 2.6 - t * 0.10, 0.1)).r;
	float b = texture(noise3, vec3(al * 0.33, v * 7.0 - t * 0.22, 0.45)).g;
	float c = texture(noise3, vec3(al * 0.9, v * 16.0 - t * 0.4, 0.7)).b;
	float lip = smoothstep(0.40, 0.50, v) * (1.0 - smoothstep(0.58, 0.74, v));
	float rid = 1.0 - abs(2.0 * mix(a, b, 0.45) - 1.0);
	float lace = smoothstep(0.86, 0.97, rid + (c - 0.5) * 0.12) * smoothstep(0.02, 0.2, v) * (1.0 - smoothstep(0.40, 0.55, v)) * 0.75;
	float foot = (1.0 - smoothstep(0.02, 0.17, v + (b - 0.5) * 0.16)) * smoothstep(0.25, 0.8, curl);
	float back = smoothstep(0.5, 0.62, v) * (1.0 - smoothstep(0.66, 1.0, v)) * smoothstep(0.46, 0.62, texture(noise3, vec3(al * 0.22, v * 1.3 + t * 0.05, 0.2)).r);
	float foam = clamp(lip * smoothstep(0.62 - 0.40 * curl, 0.80 - 0.32 * curl, b * 0.6 + a * 0.55) * (0.35 + 0.9 * curl) + lace * (0.4 + curl * 0.6) + foot * (0.5 + 0.6 * c) + back * 0.8, 0.0, 1.0);
	// falling apart on the beach: all white, boiling
	foam = mix(clamp(0.35 + smoothstep(0.35, 0.6, b * 0.5 + c * 0.5), 0.0, 1.0), foam, calm);
	// a ragged edge where the lip tears
	if (v > 0.455 && v < 0.60 && curl > 0.45 && c * 0.6 + b * 0.5 < 0.30 * smoothstep(0.455, 0.53, v)) { discard; }
	// ---- water: dark at the foot, thin and glowing green under the lip
	float thin = smoothstep(0.12, 0.98, q.z);
	vec3 V = normalize(CAMERA_POSITION_WORLD - wpos);
	float through = pow(clamp(dot(-V, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	vec3 body = mix(mix(deep.rgb, shallow.rgb, 0.06) * 0.85, mix(deep.rgb, shallow.rgb, 0.72), thin * thin);
	vec3 glow = shallow.rgb * vec3(0.75, 1.0, 0.9) * thin * thin * (0.10 + 0.55 * through) * day;
	glow *= 0.75 + 0.5 * a;
	// foam has depth: strands and holes, blue-grey in its shadows
	float thick = texture(noise3, vec3(al * 0.45, v * 6.0 - t * 0.35, 0.33)).r * 0.55 + texture(noise3, vec3(al * 1.7, v * 21.0 - t * 0.9, 0.8)).g * 0.45;
	vec3 white = mix(vec3(0.30, 0.46, 0.52), vec3(0.80, 0.86, 0.88), smoothstep(0.30, 0.66, thick));
	ALBEDO = mix(body, white, foam);
	EMISSION = glow * (1.0 - foam) + vec3(0.02, 0.03, 0.035) * foam * day;
	ROUGHNESS = mix(0.09, 0.85, foam);
	SPECULAR = mix(0.62, 0.2, foam);
	BACKLIGHT = mix(shallow.rgb * thin, vec3(0.35), foam) * 0.6;
	// small ripples in the light
	vec3 k = vec3(texture(noise3, vec3(al * 0.55, v * 9.0 - t * 0.3, 0.3)).r - 0.5, texture(noise3, vec3(al * 0.5, v * 8.0 - t * 0.28, 0.9)).g - 0.5, texture(noise3, vec3(al * 1.4, v * 20.0 - t * 0.6, 0.6)).r - 0.5);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + k * mix(0.42, 0.75, foam)), 0.0)).xyz);
}
"

var world: SphereWorld
var water: Node
var mat: ShaderMaterial
var idx := -1
var o_u := Vector3.UP            # the wave as it is now: where it comes from, two directions there, ...
var o_a := Vector3.RIGHT
var o_b := Vector3.BACK
var azi := 0.0
var front := 0.0                 # ... how far it has come (m), how high it is
var high := 0.0
var ride := 0.0                  # 0 .. 1: you float on the sea (then it does not throw over where you are)

## (Dec 26) What floats feels the wave like this: up the face, over the crest, down the long back (the
## curling lip goes over your head and falls behind)
const RIDE := [Vector2(2.2, -0.5), Vector2(1.25, -0.40), Vector2(0.75, -0.20), Vector2(0.42, 0.10), Vector2(0.18, 0.48), Vector2(-0.04, 0.84), Vector2(-0.28, 1.03),
	Vector2(-0.60, 1.0), Vector2(-1.3, 0.76), Vector2(-2.1, 0.56), Vector2(-3.0, 0.40), Vector2(-5.4, 0.05)]


static func _sample(pts: Array, t: float) -> Vector2:
	var f := t * (pts.size() - 1)
	var i := clampi(int(f), 0, pts.size() - 2)
	var u := f - i
	var p0: Vector2 = pts[maxi(i - 1, 0)]
	var p1: Vector2 = pts[i]
	var p2: Vector2 = pts[i + 1]
	var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
	return p1.cubic_interpolate(p2, p0, p3, u)


func setup(w: SphereWorld, ws: Node) -> void:
	world = w
	water = ws
	name = "Breaker"
	top_level = true
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var cu := PackedFloat32Array()
	var id := PackedInt32Array()
	for j in ROWS + 1:
		var t := j / float(ROWS)
		var a := _sample(SWELL, t)
		var b := _sample(BARREL, t)
		var e := 0.004
		var ta := (_sample(SWELL, minf(t + e, 1.0)) - _sample(SWELL, maxf(t - e, 0.0))).normalized()
		var tb := (_sample(BARREL, minf(t + e, 1.0)) - _sample(BARREL, maxf(t - e, 0.0))).normalized()
		for i in ALONG + 1:
			v.append(Vector3(a.x, a.y, 0.0))
			n.append(Vector3(ta.x, ta.y, 0.0))
			uv.append(Vector2(i / float(ALONG), t))
			cu.append_array(PackedFloat32Array([b.x, b.y, tb.x, tb.y]))
	var wdt := ALONG + 1
	for j in ROWS:
		for i in ALONG:
			var o := j * wdt + i
			id.append_array(PackedInt32Array([o, o + 1, o + wdt, o + 1, o + wdt + 1, o + wdt]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_CUSTOM0] = cu
	arr[Mesh.ARRAY_INDEX] = id
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh = m
	var sh := ShaderStore.of(CODE.replace("render_mode cull_disabled,", "render_mode cull_disabled, world_vertex_coords,"))
	mat = ShaderMaterial.new()
	mat.shader = sh
	var look := w.water_look()
	mat.set_shader_parameter("deep", look[1])
	mat.set_shader_parameter("shallow", look[0])
	mat.set_shader_parameter("noise3", Looks.noise3())
	mat.set_shader_parameter("water_r", w.water_radius())
	mat.set_shader_parameter("span", SPAN)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -400.0, Vector3.ONE * 800.0)
	visible = false


## Every frame: follows tsunami number `i` (origin on the calm sea, distance of its front, height)
func follow(o: Vector3, fr: float, h: float) -> void:
	var u := o.normalized()
	var a := u.cross(Vector3.UP if absf(u.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := u.cross(a)
	var vu := world.viewer.normalized()
	mat.set_shader_parameter("origin", u)
	mat.set_shader_parameter("e1", a)
	mat.set_shader_parameter("e2", b)
	mat.set_shader_parameter("azi", atan2(vu.dot(b), vu.dot(a)))
	mat.set_shader_parameter("front", fr)
	mat.set_shader_parameter("height", h)
	mat.set_shader_parameter("now", world.t)
	mat.set_shader_parameter("day", world.daylight)
	mat.set_shader_parameter("sun_dir", world.sun_dir)
	visible = h > 0.3
	var afloat := vu != Vector3.ZERO and world.terrain.sea_depth(vu) > 1.2 and world.viewer.length() < world.water_radius() + maxf(h, 0.0) + 3.5
	ride = move_toward(ride, 1.0 if afloat else 0.0, world.get_process_delta_time() * 0.7)
	mat.set_shader_parameter("ride", ride)
	o_u = u
	o_a = a
	o_b = b
	azi = atan2(vu.dot(b), vu.dot(a))
	front = fr
	high = h


static func _line(pts: Array, x: float) -> float:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if x >= b.x:
			return lerpf(a.y, b.y, clampf((a.x - x) / (a.x - b.x), 0.0, 1.0))
	return (pts[-1] as Vector2).y


## The wall of water at p: x = its height over the calm sea (m; -99: not here), y = 0..1 how much of it is
## under you. The same sums as in the shader above
func wall_at(p: Vector3) -> Vector2:
	if not visible or high < 0.3:
		return Vector2(-99.0, 0.0)
	var u := p.normalized()
	var wr := world.water_radius()
	var m := acos(clampf(u.dot(o_u), -1.0, 1.0)) * wr - front
	if m > high * 3.5 + 6.0 or m < -high * 8.0 - 6.0:
		return Vector2(-99.0, 0.0)
	var th := front / wr
	var ring := maxf(sin(th) * wr, 6.0)
	var off := wrapf(atan2(u.dot(o_b), u.dot(o_a)) - azi, -PI, PI)
	var s := absf(off) * ring
	if s > SPAN:
		return Vector2(-99.0, 0.0)
	var s0 := (-0.22 + sqrt(0.0484 + 3.12 * s / SPAN)) / 1.56
	var ph := azi + off
	var along := ph * ring
	var n1 := Looks.noise_at(Vector3(along * 0.0065, world.t * 0.006, 0.3), 0)
	var n2 := Looks.noise_at(Vector3(along * 0.021, world.t * 0.02, 0.8), 1)
	var dep := world.terrain.sea_depth(o_u * cos(th) + (o_a * cos(ph) + o_b * sin(ph)) * sin(th))
	var calm := smoothstep(-0.6, 1.6, dep)
	var h := high * (0.72 + 0.62 * n1) * clampf(pow(10.0 / maxf(dep, 1.0), 0.25), 1.0, 1.35) * lerpf(0.22, 1.0, calm) * (1.0 - smoothstep(0.72, 1.0, s0))
	if h < 0.2:
		return Vector2(-99.0, 0.0)
	var curl := clampf(lerpf(0.25, 1.05, 1.0 - smoothstep(3.0, 13.0, dep)) + (n2 - 0.5) * 1.5, 0.0, 1.0) * lerpf(0.3, 1.0, calm)
	curl *= 1.0 - ride * (1.0 - smoothstep(10.0, 30.0, s))
	var x := (m - (n1 - 0.5) * 9.0) / h
	if x > 2.6 or x < -5.4:
		return Vector2(-99.0, 0.0)
	var y := lerpf(_line(SWELL, x), _line(RIDE, x), curl)
	return Vector2(y * h, clampf(y, 0.0, 1.0) * calm)


## The way the wave runs at p
func way(p: Vector3) -> Vector3:
	var u := p.normalized()
	return (u * u.dot(o_u) - o_u).normalized()
