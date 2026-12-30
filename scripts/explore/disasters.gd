class_name Disasters
extends Node3D
## (Dec 24) Every planet has two disasters: the one you would expect, and a strange one. They take
## turns. Each is big enough to be seen from far away - from the open, from a cave and through the
## window of your capsule - and each wants something different from you:
##   Pebble   meteor storm: down into a crater          moonquake: out into the open, away from rocks
##   Glacia   blizzard: to the bottom of the hollow     ice geysers: keep off the glowing cracks
##   Mycelia  spore fog: up the mesa, above the fog     bat swarm: lamp off (5) and stand still
##   Aquora   tsunami: high ground                      waterspout: run from it - and mind the fish
##   Verdis   monsoon flood: up the mesa, or afloat     stampede: behind a thick tree or up on a rock
##   Ferrum   fire storm: to the bottom of the hollow   eruption: out of the glowing circles
##   Voltara  electric storm: to the bottom of the hollow ball lightning: stand still, it hunts what moves
##   Solara   sandstorm: to the bottom of the hollow    solar flare: into the shade
## (Dec 26: the storms, the fog and the flood fill the whole planet up or down to ONE height, see
## SphereTerrain.STORM_OVER / STORM_UNDER, StormAir and _rising.)
## INFO: [id, name, where to go, what the warning says, what happened when it got you, how long (s)]

const INFO := {
	"pebble": [
		["meteor", "Meteor storm", "the bottom of a deep crater", "Glowing rocks will rain down on the whole moon. Only the walls of a really deep crater catch them: get down to its bottom.", "A meteor knocked you over...", 45.0],
		["quake", "Moonquake", "open ground, away from rocks", "The whole moon is about to shake. Every rock, cliff and cave will come tumbling down: run out into the open - and don't stand on the cracks.", "The rocks came down on you...", 34.0]],
	"glacia": [
		["blizzard", "Killer blizzard", "the bottom of the ice hollow", "A killer blizzard is coming. It lies over the whole land like a white sea: only the deep hollow is lower than the storm. Get down to its bottom.", "The blizzard froze you...", 45.0],
		["geyser", "Ice geysers", "ground without glowing cracks", "The sea under the ice is boiling up. Where the snow glows blue, a fountain as high as a tower breaks through a moment later: keep moving, keep off the light.", "A fountain threw you into the sky...", 36.0]],
	"mycelia": [
		["spores", "Toxic spore fog", "the top of the mesa", "Toxic spores pour out of the ground and rise higher than a house: hills are no help. Climb the mesa (or the tallest mushroom caps) until you stand above the purple sea.", "The spores knocked you out...", 52.0],
		["bats", "Bat swarm", "the dark: lamp off, stand still", "Thousands of cave bats are waking up. They hunt light and movement: switch off your lamp (5) and stand still or sneak (Ctrl). A cave is no good idea this time.", "The bats were all over you...", 38.0]],
	"aquora": [
		["tsunami", "Tsunami", "the rock island", "A tsunami is coming! Get high above the sea: the rock island across the channel (ride a capybara or a goose over, then climb).", "The wave swept you away...", 60.0],
		["spout", "Waterspout", "away from the spout, under a tree", "A waterspout is walking ashore. It has already swallowed a school of fish - and it has to put them somewhere. Run from the spout; under a tree the fish won't hit you.", "The spout spat you out...", 42.0]],
	"verdis": [
		["flood", "Monsoon flood", "the top of the mesa", "A monsoon is coming. The flood will stand ten metres deep: hills go under. Climb the mesa to the very top - or be in your capsule, it floats.", "The flood swept you away...", 64.0],
		["stampede", "Stampede", "behind a thick tree or up on a rock", "The ground is drumming: something has frightened the big herds, and they are coming straight through here. Get behind a thick tree, up on a rock - or far out of their way.", "The herd ran you over...", 34.0]],
	"ferrum": [
		["firestorm", "Fire storm", "the bottom of the deep hollow", "A fire storm is coming: burning ash over the whole surface. Only the bottom of the deep hollow lies below it.", "The embers burned you...", 45.0],
		["eruption", "Eruption", "anywhere but the glowing circles", "The mountain behind the horizon is about to blow. Every lava bomb announces itself: the ground glows where it will land. Get out of the circles, then keep moving.", "A lava bomb got you...", 38.0]],
	"voltara": [
		["electric", "Electric storm", "the bottom of the deep hollow", "An electric storm is coming: the thunderclouds sink down to the ground and lightning hits everything in them. Get down to the bottom of the deep hollow.", "Lightning struck you...", 45.0],
		["ball", "Ball lightning", "no place - stand still", "Balls of lightning drift down from the clouds. They can't see you, they only feel what moves: when one comes close, freeze. Running makes it worse.", "The lightning ball burst on you...", 40.0]],
	"solara": [
		["sandstorm", "Sandstorm", "the bottom of the deep hollow", "A sandstorm is coming: it covers every dune and every plain. Only the bottom of the deep hollow lies below it.", "The sandstorm buried you...", 45.0],
		["flare", "Solar flare", "the shade", "The Sun is throwing a flare at us. For half a minute its light burns everything it touches: get into the shade of a rock and stay there.", "The Sun burned you...", 30.0]],
}

const NOISE_HEAD := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float amount = 1.0;
float n3(vec3 p) { return texture(noise3, p).r; }
"
## Loose stones that jump and turn while the ground shakes
const STONES := "shader_type spatial;
render_mode world_vertex_coords;
uniform float amount = 0.0;
uniform vec4 col : source_color = vec4(0.45, 0.41, 0.37, 1.0);
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float r = fract(dot(root, vec3(3.17, 5.31, 7.73)));
	float t = fract(TIME * (0.38 + r * 0.3) + r * 7.0);
	float a = t * 5.0 * (r > 0.5 ? 1.0 : -1.0);
	vec3 l = VERTEX - root;
	vec3 up = normalize(root);
	l = l * cos(a * amount) + cross(up, l) * sin(a * amount);
	VERTEX = root + l + up * 4.0 * t * (1.0 - t) * (0.5 + 2.3 * r) * amount;
}
void fragment() { ALBEDO = col.rgb; ROUGHNESS = 0.9; }
"
## Curtains of light all around the sky: what a solar flare does to the air, even by day
const AURORA := NOISE_HEAD + "uniform float heat = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float a = atan(lp.z, lp.x);
	float y = 1.0 - UV.y;
	vec2 c = vec2(cos(a), sin(a));
	vec3 col = vec3(0.0);
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float fold = n3(vec3(c * (0.55 + fi * 0.22), fi * 0.31 + TIME * 0.010));
		float ray = smoothstep(0.34, 0.70, n3(vec3(c * (3.2 + fi * 1.3), fold * 1.6 + TIME * 0.022 * (1.0 + fi * 0.4))));
		float up = y - (0.12 + fi * 0.10 + (fold - 0.5) * 0.9);
		float body = smoothstep(0.0, 0.03, up) * exp(-max(up, 0.0) * (6.5 - ray * 3.6));
		float here = smoothstep(0.36, 0.58, n3(vec3(c * 0.42, 0.7 + fi * 0.23 + TIME * 0.008)));
		float b = body * (0.30 + 1.0 * ray) * here;
		vec3 low = mix(vec3(0.03, 0.72, 0.30), vec3(1.0, 0.34, 0.02), heat * 0.8);
		vec3 top = mix(vec3(0.24, 0.07, 0.78), vec3(0.82, 0.01, 0.09), heat);
		col += mix(low, top, smoothstep(0.02, 0.26, up)) * b;
		sum += b;
	}
	float glow = heat * 0.42 * smoothstep(1.0, 0.15, y) * (0.85 + 0.15 * sin(TIME * 5.0));
	float al = clamp(sum * 1.15, 0.0, 0.92);
	vec3 light = sum > 0.001 ? col / sum : vec3(0.0);
	vec3 sky = vec3(0.95, 0.27, 0.05);
	float o = al + glow * (1.0 - al);
	ALBEDO = (light * al * 0.95 + sky * glow * (1.0 - al)) / max(o, 0.001);
	ALPHA = o * amount * smoothstep(1.0, 0.72, y);
}
"
## Water, dust or smoke that shoots up in a column
const JET := NOISE_HEAD + "uniform vec4 c1 : source_color = vec4(1.0);
uniform float speed = 1.0;
uniform float twist = 0.0;
uniform float day = 1.0;
uniform float hot = 0.0;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
	float y = 1.0 - UV.y;
	VERTEX.x += sin(TIME * 0.7 + y * 4.0) * y * twist * 0.10;
	VERTEX.z += cos(TIME * 0.6 + y * 3.4) * y * twist * 0.10;
}
void fragment() {
	float a = atan(lp.z, lp.x);
	float y = 1.0 - UV.y;
	float s = a + (twist > 0.0 ? y * 9.0 + TIME * 5.0 : 0.0);
	vec3 q = vec3(cos(s) * 0.35, y * 1.4 - TIME * speed * (twist > 0.0 ? 0.25 : 1.0), sin(s) * 0.35);
	float n = n3(q) * 0.6 + n3(q * vec3(3.0, 2.2, 3.0) + 0.3) * 0.4;
	float edge = pow(abs(dot(normalize(NORMAL), VIEW)), 1.4);
	float d = smoothstep(0.34, 0.62, n + 0.20 - y * 0.18) * edge;
	vec3 c = c1.rgb * mix(0.55, 1.25, smoothstep(0.3, 0.75, n)) * mix(0.25, 1.0, max(day, hot));
	c += vec3(1.0, 0.35, 0.05) * hot * smoothstep(0.75, 0.0, y) * 2.2 * smoothstep(0.35, 0.7, n);
	ALBEDO = c;
	ALPHA = clamp(d * amount, 0.0, 1.0) * smoothstep(1.0, 0.72, y) * smoothstep(0.0, 0.03, y + 0.02);
}
"
## A mark on the ground: a glowing ring that closes until it happens
const MARK := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform vec4 col : source_color = vec4(1.0, 0.4, 0.1, 1.0);
uniform float k = 0.0;
uniform float crack = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float n = texture(noise3, vec3(p * 0.7, 0.2)).r;
	float ring = smoothstep(0.07, 0.0, abs(r - 0.90)) + smoothstep(0.05, 0.0, abs(r - mix(0.9, 0.05, k))) * 0.9;
	float fill = (1.0 - smoothstep(0.6, 0.95, r)) * (0.15 + 0.55 * k);
	float v = 1.0;
	for (int i = 0; i < 1; i++) {
		float a = atan(p.y, p.x);
		float w = abs(fract(a / 6.28318 * 7.0 + n * 1.4) - 0.5) * r;
		v = smoothstep(0.075, 0.0, w) * step(r, 0.93);
	}
	float g = mix(ring + fill, v * (0.35 + 0.8 * k) + fill * 0.9, crack);
	ALBEDO = col.rgb * (1.0 + k * 0.6);
	ALPHA = clamp(g * (0.6 + 0.4 * sin(TIME * (6.0 + 14.0 * k))), 0.0, 1.0) * smoothstep(1.0, 0.94, r);
}
"
## Falling stars all over the sky
const STREAK := "shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, world_vertex_coords;
uniform vec3 centre;
uniform vec3 up_d = vec3(0.0, 1.0, 0.0);
uniform vec3 fall_d = vec3(0.7, -0.5, 0.0);
uniform float amount = 1.0;
varying float v_k; varying float v_a; varying float v_s;
float h(float n) { return fract(sin(n * 127.1) * 43758.5); }
void vertex() {
	float id = float(INSTANCE_ID);
	float per = 1.4 + h(id) * 2.6;
	float t = TIME / per + h(id + 3.0);
	float run = floor(t); float f = fract(t);
	vec3 x = normalize(cross(up_d, vec3(0.31, 0.17, 0.93))); vec3 z = cross(up_d, x);
	float a = h(id * 1.7 + run) * 6.28318;
	float r = 40.0 + 230.0 * h(id * 2.3 + run * 1.3);
	vec3 p0 = centre + (x * cos(a) + z * sin(a)) * r + up_d * (70.0 + 90.0 * h(id + run * 0.7));
	vec3 d = normalize(fall_d);
	vec3 head = p0 + d * f * 190.0;
	float len = 16.0 + 26.0 * h(id + 9.0);
	vec3 side = normalize(cross(d, CAMERA_POSITION_WORLD - head));
	float w = 0.40 + 0.95 * h(id + 5.0);
	VERTEX = head - d * len * UV.y + side * (UV.x - 0.5) * 2.0 * w * (1.0 - UV.y * 0.8);
	v_k = UV.y; v_s = UV.x;
	v_a = smoothstep(0.0, 0.08, f) * smoothstep(1.0, 0.8, f) * step(h(id + run * 2.0), 0.85);
}
void fragment() {
	float e = 1.0 - abs(v_s - 0.5) * 2.0;
	ALBEDO = mix(vec3(1.0, 0.92, 0.7), vec3(1.0, 0.35, 0.08), smoothstep(0.0, 0.5, v_k)) * 1.6;
	ALPHA = v_a * amount * e * pow(1.0 - v_k, 1.6);
}
"
## The bats: every one flies its own loop round the middle of the swarm
const BATS := "shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform vec3 centre;
uniform vec3 up_d = vec3(0.0, 1.0, 0.0);
uniform float spread = 6.0;
uniform float high = 3.0;
uniform float amount = 1.0;
varying float v_e;
float h(float n) { return fract(sin(n * 127.1) * 43758.5); }
vec3 at(float id, float t) {
	vec3 x = normalize(cross(up_d, vec3(0.31, 0.17, 0.93))); vec3 z = cross(up_d, x);
	float sp = (0.8 + h(id) * 1.4) * (h(id + 0.5) < 0.5 ? -1.0 : 1.0);
	float a = t * sp + h(id + 2.0) * 6.28318;
	float r = spread * (0.25 + 1.1 * h(id + 3.0)) * (1.0 + 0.35 * sin(t * 1.3 + id));
	return centre + (x * cos(a) + z * sin(a)) * r + up_d * (high * (0.15 + 1.5 * h(id + 4.0)) + sin(t * 2.1 + id * 3.0) * 0.6);
}
void vertex() {
	float id = float(INSTANCE_ID);
	float t = TIME * 1.5;
	vec3 p = at(id, t);
	vec3 q = at(id, t + 0.05);
	vec3 f = normalize(q - p + vec3(1e-4));
	vec3 s = normalize(cross(f, up_d));
	vec3 u = cross(s, f);
	vec3 l = VERTEX - MODEL_MATRIX[3].xyz;
	float flap = sin(TIME * (17.0 + h(id) * 9.0) + id) * 0.85;
	float k = step(h(id + 7.0), amount) * (0.75 + 0.6 * h(id + 8.0));
	float ay = abs(l.x);
	VERTEX = p + (s * l.x * cos(flap) + u * (l.y + ay * sin(flap)) - f * l.z) * k;
	NORMAL = normalize(u + s * sign(l.x) * 0.4);
	v_e = COLOR.r;
}
void fragment() {
	ALBEDO = mix(vec3(0.055, 0.035, 0.065), vec3(0.20, 0.10, 0.16), clamp(BACKLIGHT.r, 0.0, 1.0));
	EMISSION = vec3(1.0, 0.75, 0.25) * step(0.9, v_e) * 1.6;
	ROUGHNESS = 0.7;
	BACKLIGHT = vec3(0.30, 0.10, 0.14);
}
"
## A ball of lightning
const BALL := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float hot = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float n = texture(noise3, lp * 0.9 + vec3(TIME * 0.35, -TIME * 0.22, TIME * 0.27)).r;
	float arc = smoothstep(0.045, 0.0, abs(n - 0.5)) + smoothstep(0.03, 0.0, abs(texture(noise3, lp * 1.9 - TIME * 0.4).r - 0.52)) * 0.7;
	float core = pow(nv, 5.0);
	vec3 c = mix(vec3(0.35, 0.55, 1.0), vec3(1.0, 0.55, 0.9), hot);
	ALBEDO = c * (arc * 1.4 + pow(nv, 1.5) * 0.30) + vec3(1.0) * core * 1.3;
	ALPHA = clamp(arc + core + nv * 0.35, 0.0, 1.0);
}
"

## A lava bomb: a black crust that breaks open while it tumbles, white-hot inside
const BOMB := "shader_type spatial;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform float heat = 1.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float a = texture(noise3, lp * 0.55).r; float b = texture(noise3, lp * 1.3 + 0.4).g; float c = texture(noise3, lp * 3.1).b;
	float crack = 1.0 - smoothstep(0.0, 0.075, abs(a * 0.6 + b * 0.4 - 0.5 + (c - 0.5) * 0.08));
	float glow = smoothstep(0.52, 0.72, b * 0.6 + c * 0.4);
	ALBEDO = vec3(0.035, 0.022, 0.018) * (0.6 + c);
	EMISSION = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.62, 0.18), crack) * (crack * 2.2 + glow * 0.75) * (0.85 + 0.15 * sin(TIME * 9.0 + a * 20.0)) + vec3(0.30, 0.05, 0.01) * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	EMISSION *= heat;
	ROUGHNESS = 0.9;
}
"

var es: ExploreScreen
var w: SphereWorld
var kind := ""
var raging := false
var t := 0.0                     # seconds since it broke loose
var warn_t := 0.0
var k := 0.0                     # how strong it is right now (0..1)
var root: Node3D
var air: StormAir                # the storm itself: blowing snow, ash, sand, cloud or spore fog
var air_from := Vector3.UP       # where on the planet it was born
var air_wind := Vector3.RIGHT
var air_s := 0.0                 # how far that is from you (m)
var aurora: MeshInstance3D
var sea_h := -999.0              # height of the rising fog / water over the planet's zero level
var sea_top := 0.0
var told := false
var streaks: MultiMeshInstance3D
var stones: MultiMeshInstance3D
var stones_at := Vector3.ZERO
var bats: MultiMeshInstance3D
var bat_c := Vector3.ZERO
var bat_near := 0.0
var spout: MeshInstance3D
var spout_p := Vector3.ZERO
var spout_d := Vector3.ZERO
var plume: Node3D
var balls: Array = []
var herd: Array = []
var herd_d := Vector3.ZERO
var marks: Array = []            # [node, material, place, seconds left, seconds in all, kind]
var things: Array = []           # falling things: [node, place, velocity, what, age]
var cd := 0.0
var cd2 := 0.0
var hit_cd := 0.0
var snd: AudioStreamPlayer
var sun_e := 0.0
var note := ""                   # what the banner says about you right now
var _codes := {}
var fish_mesh: ArrayMesh


static func info(pid: String, i: int) -> Array:
	return (INFO[pid] as Array)[i % 2]


func setup(s: ExploreScreen) -> void:
	es = s
	w = s.world
	snd = AudioStreamPlayer.new()
	snd.volume_db = -60.0
	add_child(snd)


## One material of every kind the disasters use (the loading screen draws them once: the first storm
## then starts without a jerk)
## The materials that this planet's two disasters will need: [material, drawn many times at once]
func warm_mats(pid: String) -> Array:
	const NEEDS := {
		"meteor": [[STREAK, true]], "quake": [[MARK, false], [STONES, true]],
		"blizzard": [["air", false]], "geyser": [[MARK, false], [JET, false]],
		"spores": [["air", false]], "bats": [[BATS, true]],
		"tsunami": [], "spout": [[JET, false]],
		"flood": [["tide", false]], "stampede": [],
		"firestorm": [["air", false]], "eruption": [[JET, false], [BOMB, false], [MARK, false]],
		"electric": [["air", false]], "ball": [[BALL, false]],
		"sandstorm": [["air", false]], "flare": [[AURORA, false]],
	}
	var o := []
	for d: Array in INFO.get(pid, []):
		for n: Array in NEEDS.get(str(d[0]), []):
			if str(n[0]) == "tide":
				if w.tide != null:
					o.append_array([[w.tide.near_mat, false], [w.tide.far_mat, false], [w.tide.near_under, false], [w.tide.far_under, false]])
				continue
			if str(n[0]) == "air":
				var a := _make_air(str(d[0]))
				o.append([a.mat, false])
				a.free()
				continue
			o.append([_mat(str(n[0])), bool(n[1])])
	return o


func _mat(code: String, params := {}) -> ShaderMaterial:
	if not _codes.has(code):
		var sh := ShaderStore.of(code)
		_codes[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _codes[code]
	m.set_shader_parameter("noise3", Looks.noise3())
	for p: String in params:
		m.set_shader_parameter(p, params[p])
	return m


func _node(mesh: Mesh, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else root).add_child(n)
	return n


func _loop(f: String) -> void:
	snd.stream = es._load_loop("res://audio/ambient/%s.wav" % f)
	if snd.stream:
		snd.play()


func _tube(r0: float, r1: float, h: float, seg := 48, bend := 1.0) -> ArrayMesh:
	var prof := []
	for i in 13:
		var y := float(i) / 12.0
		prof.append(Vector2(lerpf(r0, r1, pow(y, bend)), y * h))
	prof.reverse()
	var m := Suit.turned(prof, seg)
	# height as uv
	var a := Geo.arrays(m, 0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv := PackedVector2Array()
	for p in v:
		uv.append(Vector2(0, 1.0 - p.y / h))
	a[Mesh.ARRAY_TEX_UV] = uv
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return Geo.keep(o, a)


func me() -> Vector3:
	return w.player_pos()


func out() -> bool:
	return es.mode == "foot" and not es.leaving and not es.cine_on


# ================================================================== begin, rage, end
## The warning: from now on you see it coming
## Where it comes from: always more or less in front of the capsule's window, so that you see it
## from your seat as well
func _ahead(spread: float) -> Vector3:
	var u := me().normalized()
	var h := es.capsule.heading
	h = (h - u * h.dot(u)).normalized()
	if h.length() < 0.5:
		h = SphereTerrain.surface_basis(u, randf() * TAU).x
	return h.rotated(u, randf_range(-spread, spread))


func begin(id: String) -> void:
	stop()
	kind = id
	raging = false
	told = false
	t = 0.0
	warn_t = 0.0
	k = 0.0
	note = ""
	root = Node3D.new()
	add_child(root)
	var p := me()
	var u := p.normalized()
	if AIR.has(id):
		_air(id)
	match id:
		"meteor":
			_streaks()
		"blizzard":
			_loop("wind")
		"firestorm":
			_loop("lavahiss")
		"electric":
			pass
		"sandstorm":
			_loop("wind")
		"spores":
			_loop("spores")
		"flood":
			_rising()
			_loop("rain")
		"tsunami":
			pass
		"quake":
			_stones()
			_loop("quake")
		"geyser":
			_loop("quake")
		"bats":
			_bats()
			_loop("swarm")
		"spout":
			spout_d = -_ahead(0.35)
			spout_p = p - spout_d * 120.0
			spout = _node(_tube(1.6, 17.0, 78.0, 40, 1.9), _mat(JET, {"c1": Color("#c8d8e4"), "twist": 1.0, "speed": 1.0}))
			_node(_tube(1.0, 9.0, 74.0, 32, 1.9), _mat(JET, {"c1": Color("#8fa8ba"), "twist": 1.0, "speed": 1.4}), spout)
			_node(_tube(6.0, 2.4, 5.0, 32), _mat(JET, {"c1": Color("#eef4f8"), "twist": 1.0, "speed": 0.8}), spout)
			_loop("tornado")
		"stampede":
			herd_d = -_ahead(0.3)
			_loop("stampede")
		"eruption":
			_volcano(p)
			_loop("quake")
		"ball":
			_loop("ballbolt")
		"flare":
			sun_e = w.sun.light_energy
			aurora = _node(_tube(1.0, 0.62, 1.0, 96), _mat(AURORA, {"amount": 0.0}))
			aurora.sorting_offset = -20.0
			_loop("flare")


func rage() -> void:
	raging = true
	t = 0.0
	cd = 0.5
	cd2 = 1.5
	match kind:
		"eruption":
			w.play_sfx("erupt", 1.0)
			es.shake = maxf(es.shake, 0.5)
		"quake":
			w.play_sfx("erupt", 0.6)
			es.shake = maxf(es.shake, 0.6)
		"stampede":
			_herd()
		"ball":
			for i in 7:
				_ball()
		"geyser":
			w.play_sfx("icecrack", 1.0)


func stop() -> void:
	kind = ""
	raging = false
	k = 0.0
	sea_h = -999.0
	bat_near = 0.0
	if es and is_instance_valid(es.capsule):
		es.capsule.lift_want = 0.0
	if sun_e > 0.0:
		sun_e = 0.0
		flare_k = 1.0
		w.flare_k = 1.0
		w.env.tonemap_exposure = 1.15
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	for h: Array in herd:
		if is_instance_valid(h[0]):
			(h[0] as Node).queue_free()
	herd.clear()
	balls.clear()
	marks.clear()
	things.clear()
	air = null
	if w != null:
		w.storm = null
		if w.tide_on:
			w.tide_on = false
			w.tide.visible = false
			w.tide.process_mode = Node.PROCESS_MODE_DISABLED
	aurora = null
	streaks = null
	stones = null
	bats = null
	spout = null
	plume = null
	if snd:
		snd.stop()


## How safe a place is: 1 safe .. 0 out in it; -1 = this one hurts you in other ways (no bar)
func safety(p: Vector3) -> float:
	if air != null:
		return 1.0 - air.at(p + p.normalized() * (0.7 if w.storm_side > 0.0 else 1.0), w.storm_side, air_from)
	match kind:
		"flood":
			var top := sea_h + 0.12
			var dry := smoothstep(top - 0.25, top + 0.25, p.length() - w.radius)
			# (an animal that swims carries you through it; by yourself you last a little while)
			return maxf(dry, 1.0 if es.riding != null and es.riding.water_mount() else (0.10 if es.explorer.swimming else 0.0))
		"quake":
			var near := 99.0
			for o: Array in w.obstacles_near(p):
				if float(o[1]) > 0.55:
					near = minf(near, (o[0] as Vector3).distance_to(p) - float(o[1]))
			note = "you stand in the open - good" if near > 5.0 else "the rocks next to you are coming down!"
			return smoothstep(2.0, 5.5, near)
		"bats":
			note = "they can't see you" if bat_near < 0.3 else "they smell your lamp and hear your steps!"
			return 1.0 - bat_near
		"flare":
			if w.sun_dir.dot(p.normalized()) < 0.02:
				note = "the Sun is behind the planet"
				return 1.0
			var free := w.ray_free(p + p.normalized() * 0.9, w.sun_dir, 70.0)
			note = "you are in the shade" if not free else "you stand in the sunlight!"
			return 0.0 if free else 1.0
		"geyser", "spout", "stampede", "eruption", "ball", "tsunami":
			return -1.0
	return w.player_safety(p)


func strike(damage: float, dir: Vector3, up_v: float) -> void:
	if hit_cd > 0.0 or not out():
		return
	hit_cd = 1.6
	if es.riding:
		es._dismount()
	es.struck_by(damage, dir, str(info(w.pid, 0)[1] if str(info(w.pid, 0)[0]) == kind else info(w.pid, 1)[1]).to_lower(), up_v)


# ================================================================== every frame
func update(delta: float) -> void:
	if kind == "":
		return
	hit_cd -= delta
	if raging:
		t += delta
	else:
		warn_t += delta
	k = move_toward(k, 1.0 if raging else clampf(warn_t / 30.0, 0.0, 1.0) * 0.45, delta * 0.35)
	if snd.playing:
		snd.volume_db = lerpf(snd.volume_db, linear_to_db(maxf(k * (0.55 if es.inside_view() else 0.95), 0.001)), minf(1.0, delta * 2.0))
	var u := me().normalized()
	if air != null:
		_air_update(delta, u)
	match kind:
		"meteor":
			var sm := streaks.material_override as ShaderMaterial
			sm.set_shader_parameter("centre", me())
			sm.set_shader_parameter("up_d", u)
			var b := SphereTerrain.surface_basis(u, 0.6)
			sm.set_shader_parameter("fall_d", (b.x - u * 0.62).normalized())
			sm.set_shader_parameter("amount", clampf(k * 1.3, 0.0, 1.0))
		"flood": _sea_update(delta)
		"tsunami":
			# (Dec 26: your capsule floats on the wave, see Capsule - no water in the cabin)
			if es.capsule.lift_h > 0.5 and not told and es.pilot != null and es.pilot.inside:
				told = true
				es.pilot.say("We are floating. Nobody told me I can do that.", false, 5.0)
		"quake": _quake(delta, u)
		"geyser": _geysers(delta, u)
		"bats": _bats_update(delta, u)
		"spout": _spout_update(delta)
		"stampede": _stampede(delta, u)
		"eruption": _eruption(delta, u)
		"ball": _balls_update(delta, u)
		"flare": _flare(delta)
	_marks_update(delta)
	_things_update(delta)


# ------------------------------------------------------------------ the air of a storm
## (Dec 26) [side: 1 = everything above the level, -1 = everything below it, light, dark, density per metre,
## how soft its edge is, how high it stands, embers, how fast it blows (m/s)]
const AIR := {
	"blizzard": [1.0, Color("#eef4fa"), Color("#8ea4ba"), 0.17, 1.0, 24.0, 0.0, 14.0],
	"firestorm": [1.0, Color("#8a4420"), Color("#1e100b"), 0.14, 1.0, 26.0, 1.0, 12.0],
	"electric": [1.0, Color("#5c5a88"), Color("#16152c"), 0.10, 1.2, 30.0, 0.0, 10.0],
	"sandstorm": [1.0, Color("#e0b478"), Color("#8f6030"), 0.17, 1.0, 26.0, 0.0, 14.0],
	"spores": [-1.0, Color("#a862cc"), Color("#3e1a62"), 0.15, 1.3, 26.0, 0.0, 1.4],
}


func _make_air(id: String) -> StormAir:
	var c: Array = AIR[id]
	return StormAir.make(w, c[0], c[1], c[2], c[3], c[4], c[5], c[6])


func _air(id: String) -> void:
	air = _make_air(id)
	root.add_child(air)
	var u := me().normalized()
	var a := _ahead(0.3)
	air_s = minf(120.0, w.radius * 1.7)
	air_from = u.rotated(u.cross(a).normalized(), air_s / w.radius)
	air.param("from_d", air_from)
	w.storm = air
	w.storm_side = float(AIR[id][0])
	w.storm_from = air_from
	if w.storm_side > 0.0:
		air.level = float(SphereTerrain.STORM_OVER.get(w.pid, 0.0))
		air.front = 4.0
		# (it blows from where it comes from)
		air_wind = (-a).normalized()
	else:
		sea_top = float(SphereTerrain.STORM_UNDER.get(w.pid, 8.0))
		air.level = w.terrain.height(es.capsule.position.normalized()) - 6.0
		air.front = 9999.0
	air.blow(Vector3.ZERO, 0.0)


func _air_update(delta: float, u: Vector3) -> void:
	var c: Array = AIR[kind]
	if w.storm_side > 0.0:
		w.weather.wind_dir = w.weather.wind_dir.lerp(air_wind, minf(1.0, delta * 0.6)).normalized()
	var wd: Vector3 = w.weather.wind_dir
	wd = (wd - u * wd.dot(u)).normalized()
	air.blow(wd * float(c[7]) * (0.6 + 0.4 * k), delta)
	air.param("amount", smoothstep(0.0, 4.0, warn_t))
	air.param("near0", 3.3 if es.pilot != null and es.pilot.inside else 0.15)
	if w.storm_side > 0.0:
		# a wall over the horizon that comes closer, runs over you and on round the planet; at the end
		# it moves on and leaves you in clear air
		if not raging:
			air.front = lerpf(4.0, air_s - 24.0, smoothstep(0.0, 1.0, clampf(warn_t / 30.0, 0.0, 1.0)))
		else:
			air.front += delta * (13.0 if air.front < air_s + 30.0 else 30.0)
			if es.hz_left < 9.0:
				air.tail = maxf(air.tail, 0.0) + delta * maxf(30.0, (PI * w.radius + 40.0) / 9.0)
		air.param("flash", pow(maxf(0.0, sin(es.t * 3.7) * sin(es.t * 9.1 + 1.0)), 12.0) * 2.0 if kind == "electric" else 0.0)
		var inside := w.in_storm(me() + u * 0.7)
		note = "the storm goes over you - stay down here" if inside < 0.35 else ("it is coming!" if air.front < air_s - 2.0 else "you are in the middle of it - get down into the hollow!")
	else:
		var g := w.terrain.height(es.capsule.position.normalized())
		var want := g - 3.5 + 4.6 * clampf(warn_t / 30.0, 0.0, 1.0) if not raging else (sea_top if es.hz_left > 7.0 else g - 6.0)
		air.level = move_toward(air.level, want, delta * (0.62 if want > air.level else 2.2))
		note = "you stand above it" if safety(me()) > 0.6 else "you breathe spores - climb!"


# ------------------------------------------------------------------ meteors all over the sky
func _streaks() -> void:
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Z
	q.subdivide_depth = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = 190
	for i in 190:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	streaks = MultiMeshInstance3D.new()
	streaks.multimesh = mm
	streaks.material_override = _mat(STREAK)
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streaks.custom_aabb = AABB(Vector3.ONE * -900.0, Vector3.ONE * 1800.0)
	root.add_child(streaks)


# ------------------------------------------------------------------ the monsoon flood
## (Dec 26) The water of the flood is a real sea (WaterSurface, the same as on Aquora, in the brown-green
## of the forest floor): waves, foam at the slopes, rings round everything that moves in it. It rises over
## the whole planet to a height at which only the mesa and the highest peaks still look out. You swim in it,
## the animals swim in it, your capsule floats on it.
func _rising() -> void:
	var g := w.terrain.height(es.capsule.position.normalized())
	sea_top = w.tide.own
	sea_h = g - 5.0
	w.tide.set_sunk(sea_top - sea_h)
	w.tide.refresh_depth()
	w.tide.visible = true
	w.tide.process_mode = Node.PROCESS_MODE_INHERIT
	w.tide_on = true


func _sea_update(delta: float) -> void:
	var g := w.terrain.height(es.capsule.position.normalized())
	var want := g - 3.5 + 3.9 * clampf(warn_t / 30.0, 0.0, 1.0)
	var pace := 0.35
	if raging:
		want = sea_top if es.hz_left > 10.0 else g - 6.0
		pace = 0.46 if es.hz_left > 10.0 else 1.6
	sea_h = move_toward(sea_h, want, delta * pace)
	w.tide.set_sunk(sea_top - sea_h)
	var cabin := es.pilot != null and es.pilot.inside
	var lift := clampf(sea_h - g - 0.25, 0.0, 14.0)
	if lift > 0.5 and es.capsule.lift_h <= 0.5 and cabin and raging:
		es.pilot.say("We are floating. Nobody told me I can do that.", false, 5.0)
	es.capsule.lift_want = lift
	var deep := sea_h - (me().length() - w.radius)
	note = "you stand above it" if deep < 0.0 else ("your animal swims with you" if es.riding != null and es.riding.water_mount() else "the flood carries you off - get up the mesa!")
	if out() and deep > 0.35 and es.riding == null:
		# the current carries you along, gently
		var u := me().normalized()
		var f := SphereTerrain.surface_basis(u, 0.8).x
		es.explorer.vel += f * delta * 2.2 * clampf(deep, 0.0, 1.2)


# ------------------------------------------------------------------ moonquake
func _stones() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = RockKit.boulder(w.rng)
	mm.instance_count = 170
	stones = MultiMeshInstance3D.new()
	stones.multimesh = mm
	stones.material_override = _mat(STONES)
	stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(stones)
	stones_at = Vector3.ZERO


func _quake(delta: float, u: Vector3) -> void:
	# waves of shaking, each announced by a deep rumble
	var pulse := pow(maxf(0.0, sin(t * 0.95)), 2.0) if raging else 0.25 * k
	es.shake = maxf(es.shake, 0.10 * k + 0.34 * pulse * k)
	(stones.material_override as ShaderMaterial).set_shader_parameter("amount", clampf(k * (0.3 + pulse), 0.0, 1.0))
	if stones_at.distance_to(me()) > 12.0:
		stones_at = me()
		for i in 170:
			var b := SphereTerrain.surface_basis(u, randf() * TAU)
			var p := w.ground_point(me() + b.x * randf_range(1.5, 26.0))
			var s := randf_range(0.06, 0.26) * (2.6 if randf() < 0.12 else 1.0)
			stones.multimesh.set_instance_transform(i, Transform3D(SphereTerrain.surface_basis(p.normalized(), randf() * TAU).scaled(Vector3.ONE * s), p))
		stones.custom_aabb = AABB(me() - Vector3.ONE * 40.0, Vector3.ONE * 80.0)
	if not raging:
		return
	cd -= delta
	if cd <= 0.0:
		cd = randf_range(1.6, 2.8)
		es._cloud_dust(w.ground_point(me() + SphereTerrain.surface_basis(u, randf() * TAU).x * randf_range(3.0, 14.0)), 0.8)
	cd2 -= delta
	if cd2 <= 0.0:
		cd2 = randf_range(2.6, 4.2)
		# a crack opens: get off it
		var p2 := w.ground_point(me() + SphereTerrain.surface_basis(u, randf() * TAU).x * randf_range(0.0, 5.0))
		_mark(p2, 2.6, 1.5, Color("#8fd0ff"), "crack")
	# rocks next to you: they come down
	if out() and safety(me()) < 0.5 and pulse > 0.75 and randf() < delta * 0.9:
		var from := me() + u * 7.0 + SphereTerrain.surface_basis(u, randf() * TAU).x * 2.0
		_throw(from, -u * 2.0, "rock", randf_range(0.35, 0.7))


# ------------------------------------------------------------------ marks: something happens here in a moment
func _mark(p: Vector3, r: float, wait: float, col: Color, what: String) -> void:
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * r * 2.0
	q.subdivide_width = 6
	q.subdivide_depth = 6
	var m := _mat(MARK, {"col": col, "crack": 1.0 if what in ["crack", "geyser"] else 0.0})
	var u := p.normalized()
	# (laid onto the ground, corner by corner)
	var a := q.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b := SphereTerrain.surface_basis(u, randf() * TAU)
	for i in vs.size():
		var g := p + b.x * vs[i].x + b.z * vs[i].z
		var gu := g.normalized()
		vs[i] = gu * (w.floor_radius(g) + 0.07) - p
	a[Mesh.ARRAY_VERTEX] = vs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var n := _node(am, m)
	n.position = p
	marks.append([n, m, p, wait, wait, what, r])


func _marks_update(delta: float) -> void:
	for i in range(marks.size() - 1, -1, -1):
		var e: Array = marks[i]
		e[3] = float(e[3]) - delta
		(e[1] as ShaderMaterial).set_shader_parameter("k", 1.0 - clampf(float(e[3]) / float(e[4]), 0.0, 1.0))
		if float(e[3]) > 0.0:
			continue
		marks.remove_at(i)
		var p: Vector3 = e[2]
		var r: float = e[6]
		(e[0] as Node3D).queue_free()
		var d := me().distance_to(p)
		match str(e[5]):
			"geyser": _burst(p, r, d)
			"crack":
				w.play_sfx("boom", clampf(1.2 - d / 25.0, 0.1, 0.9))
				es._cloud_dust(p, 0.9)
				if d < r * 0.8:
					strike(18.0, (me() - p).normalized(), 3.0)
			"spot": pass


# ------------------------------------------------------------------ ice geysers
func _geysers(delta: float, u: Vector3) -> void:
	es.shake = maxf(es.shake, 0.05 * k)
	cd -= delta
	if cd > 0.0 or (not raging and warn_t < 8.0):
		return
	cd = randf_range(0.55, 1.1) if raging else 3.0
	var b := SphereTerrain.surface_basis(u, randf() * TAU)
	# some right where you are going, some far away (you see them from everywhere)
	var near := raging and randf() < 0.5
	var p := me() + (w.player_velocity() * 1.3 + b.x * randf_range(0.0, 4.5) if near and out() else b.x * randf_range(9.0, 70.0))
	p = w.ground_point(p)
	if p.distance_to(es.capsule.position) < 3.4:
		return
	_mark(p, 2.0, 1.75, Color("#8ac6e4"), "geyser")


func _burst(p: Vector3, r: float, d: float) -> void:
	var u := p.normalized()
	var h := randf_range(24.0, 46.0)
	var n := _node(_tube(r * 0.42, r * 1.7, h, 20, 1.6), _mat(JET, {"c1": Color("#dcf0fc"), "speed": 1.7, "day": clampf(w.daylight, 0.2, 1.0)}))
	n.transform = Transform3D(SphereTerrain.surface_basis(u, 0.0), p - u * 0.2)
	n.scale = Vector3(0.6, 0.05, 0.6)
	var pt := CPUParticles3D.new()
	pt.amount = 46
	pt.lifetime = 2.6
	pt.explosiveness = 0.15
	pt.direction = Vector3.UP
	pt.spread = 9.0
	pt.initial_velocity_min = 15.0
	pt.initial_velocity_max = 27.0
	pt.gravity = -u * 9.0
	pt.local_coords = false
	pt.scale_amount_min = 0.4
	pt.scale_amount_max = 1.5
	pt.mesh = Particles.soft_quad(0.9)
	pt.material_override = Particles.material(Color(0.90, 0.97, 1.0, 0.7), false)
	n.add_child(pt)
	pt.top_level = true
	pt.global_transform = Transform3D(SphereTerrain.surface_basis(u, 0.0), p)
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_callback(func() -> void: pt.emitting = false)
	tw.tween_property(n, "scale", Vector3(1.3, 0.02, 1.3), 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(1.2)
	tw.tween_callback(n.queue_free)
	w.play_sfx("icecrack" if randf() < 0.5 else "splash", clampf(1.3 - d / 40.0, 0.12, 1.0))
	if d < 14.0:
		es.shake = maxf(es.shake, 0.4 - d * 0.02)
	if d < r + 0.35 and out():
		strike(16.0, (me() - p).normalized(), 12.5)
		es.show_toast("Whoosh! Steer in the air - and mind the landing.", UI.CYAN)


# ------------------------------------------------------------------ bats
func _bats() -> void:
	# a body, two wings with a scalloped edge, two shining eyes
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var tri := func(a: Vector3, b: Vector3, d: Vector3, e := 0.0) -> void:
		v.append_array(PackedVector3Array([a, b, d]))
		for i in 3:
			c.append(Color(e, 0, 0))
	for sx: float in [-1.0, 1.0]:
		tri.call(Vector3(0, 0.0, -0.07), Vector3(sx * 0.13, 0.015, -0.10), Vector3(sx * 0.03, 0, 0.06))
		tri.call(Vector3(sx * 0.13, 0.015, -0.10), Vector3(sx * 0.27, 0.0, -0.02), Vector3(sx * 0.15, 0, 0.05))
		tri.call(Vector3(sx * 0.13, 0.015, -0.10), Vector3(sx * 0.15, 0, 0.05), Vector3(sx * 0.03, 0, 0.06))
		tri.call(Vector3(sx * 0.27, 0.0, -0.02), Vector3(sx * 0.23, 0, 0.07), Vector3(sx * 0.15, 0, 0.05))
		tri.call(Vector3(sx * 0.022, 0.03, -0.09), Vector3(sx * 0.030, 0.075, -0.075), Vector3(sx * 0.004, 0.034, -0.075))
		tri.call(Vector3(sx * 0.008, 0.018, -0.122), Vector3(sx * 0.018, 0.024, -0.118), Vector3(sx * 0.010, 0.030, -0.118), 1.0)
		tri.call(Vector3(0, -0.03, -0.02), Vector3(sx * 0.03, 0.01, -0.08), Vector3(0, -0.005, 0.08))
		tri.call(Vector3(0, 0.035, -0.06), Vector3(sx * 0.03, 0.01, -0.08), Vector3(0, -0.005, 0.08))
		tri.call(Vector3(0, 0.035, -0.06), Vector3(sx * 0.03, 0.01, -0.08), Vector3(0, 0.0, -0.13))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	var nn := PackedVector3Array()
	nn.resize(v.size())
	nn.fill(Vector3.UP)
	a[Mesh.ARRAY_NORMAL] = nn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = 420
	for i in 420:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	bats = MultiMeshInstance3D.new()
	bats.multimesh = mm
	bats.material_override = _mat(BATS)
	bats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bats.custom_aabb = AABB(Vector3.ONE * -900.0, Vector3.ONE * 1800.0)
	root.add_child(bats)
	var u := me().normalized()
	bat_c = me() + SphereTerrain.surface_basis(u, randf() * TAU).x * 70.0 + u * 26.0


func _bats_update(delta: float, u: Vector3) -> void:
	var lamp := es.lamp.light_energy > 0.2
	var loud := es.explorer.speed() > Explorer.SNEAK + 0.5 or es.riding != null
	var found := raging and out() and (lamp or loud)
	bat_near = move_toward(bat_near, 1.0 if found else 0.0, delta * (0.40 if found else 0.30))
	# a dark cloud that searches; when it has found you it closes in
	var circle := SphereTerrain.surface_basis(u, es.t * 0.35).x * lerpf(15.0, 0.0, bat_near)
	var want := me() + circle + u * (lerpf(9.0, 0.9, bat_near) if raging else 20.0)
	bat_c = bat_c.lerp(want, minf(1.0, delta * (0.9 if raging else 0.25)))
	var m := bats.material_override as ShaderMaterial
	m.set_shader_parameter("centre", bat_c)
	m.set_shader_parameter("up_d", u)
	m.set_shader_parameter("spread", lerpf(11.0, 2.3, bat_near))
	m.set_shader_parameter("high", lerpf(5.0, 1.0, bat_near))
	m.set_shader_parameter("amount", clampf(0.25 + k, 0.0, 1.0))
	if bat_near > 0.75:
		es.shake = maxf(es.shake, 0.05)
		cd -= delta
		if cd <= 0.0:
			cd = 1.1
			w.play_sfx("screech", 0.4)


# ------------------------------------------------------------------ waterspout and flying fish
func _spout_update(delta: float) -> void:
	var u := spout_p.normalized()
	var to := me() - spout_p
	var v := 5.2 if raging else 1.6
	# it wanders towards you, but turns slowly: you can outrun it sideways
	var flat := (to - u * to.dot(u))
	var hd := flat.normalized() if flat.length() > 1.0 else spout_d
	spout_d = spout_d.slerp(hd, minf(1.0, delta * (0.42 if t < 26.0 else 0.0))).normalized() if spout_d.dot(hd) > -0.95 else spout_d.rotated(u, delta)
	spout_d = (spout_d + SphereTerrain.surface_basis(u, 0.0).x * sin(es.t * 0.8) * 0.02).normalized()
	spout_p += spout_d * v * delta
	u = spout_p.normalized()
	spout_p = u * w.floor_radius(spout_p)
	spout.global_transform = Transform3D(SphereTerrain.surface_basis(u, 0.0), spout_p - u * 1.0)
	for c in [spout] + spout.get_children():
		((c as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("amount", clampf(0.35 + k, 0.0, 1.0))
		((c as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("day", clampf(w.daylight, 0.2, 1.0))
	var d := me().distance_to(spout_p)
	note = "the spout is %d m away" % int(d)
	if out() and raging:
		if d < 20.0 and es.riding == null:
			# it pulls
			var pu := me().normalized()
			var pull := spout_p - me()
			pull = (pull - pu * pull.dot(pu)).normalized()
			es.explorer.vel += (pull * 0.75 + pu.cross(pull) * 0.9) * delta * 13.0 * (1.0 - d / 20.0)
			es.shake = maxf(es.shake, 0.10 * (1.0 - d / 20.0))
		if d < 3.2:
			strike(20.0, spout_d, 14.0)
			es.show_toast("You are flying! At least you have company: fish.", UI.CYAN)
	cd -= delta
	if cd <= 0.0 and (raging or warn_t > 14.0):
		cd = randf_range(0.25, 0.7) if raging else 1.6
		var pu2 := me().normalized()
		var b := SphereTerrain.surface_basis(pu2, randf() * TAU)
		var p := me() + b.x * randf_range(0.0, 16.0) + pu2 * randf_range(16.0, 26.0)
		_throw(p, b.z * randf_range(-3.0, 3.0) - pu2 * 3.0, "fish", randf_range(0.75, 1.5))


func _fish() -> ArrayMesh:
	if fish_mesh != null:
		return fish_mesh
	var kt := Suit.Kit.new()
	kt.add(Suit.turned([Vector2(0.001, 0.17), Vector2(0.028, 0.14), Vector2(0.052, 0.06), Vector2(0.050, -0.02), Vector2(0.026, -0.11), Vector2(0.012, -0.15), Vector2(0.001, -0.16)], 14, 0.55), Color("#9fc4d4"), Suit.SHELL)
	kt.add(Suit.turned([Vector2(0.001, 0.165), Vector2(0.024, 0.135), Vector2(0.046, 0.05), Vector2(0.040, -0.04), Vector2(0.001, -0.12)], 12, 0.5), Color("#f0efe4"), Suit.SHELL, Suit.at(Vector3(0.012, 0, 0)))
	for s: float in [-1.0, 1.0]:
		kt.add(Suit.rbox(Vector3(0.035, 0.045, 0.004), 0.004), Color("#e88a3a"), Suit.SHELL, Suit.at(Vector3(s * 0.026, -0.185, 0), Vector3(0, 0, s * 0.6)))
		kt.add(Suit.ball(0.010, 8, 6), Color("#f4f4ee"), Suit.SHELL, Suit.at(Vector3(-0.014, 0.115, s * 0.020)))
		kt.add(Suit.ball(0.006, 8, 6), Color("#101014"), Suit.SHELL, Suit.at(Vector3(-0.016, 0.117, s * 0.027)))
	kt.add(Suit.rbox(Vector3(0.022, 0.05, 0.003), 0.003), Color("#e88a3a"), Suit.SHELL, Suit.at(Vector3(-0.052, 0.0, 0), Vector3(0, 0, 0.35)))
	fish_mesh = kt.mesh()
	return fish_mesh


# ------------------------------------------------------------------ things that fly and fall
func _throw(p: Vector3, v: Vector3, what: String, size: float) -> void:
	var n: MeshInstance3D
	match what:
		"fish":
			n = _node(_fish(), Suit.make_mat())
			n.scale = Vector3.ONE * size * 1.7
		"rock":
			n = _node(RockKit.boulder(w.rng), RockKit.material(Color("#5f574e")))
			n.scale = Vector3.ONE * size
		_:
			n = _node(RockKit.boulder(w.rng), _mat(BOMB))
			n.scale = Vector3.ONE * size
			var pt := CPUParticles3D.new()
			pt.amount = 26
			pt.lifetime = 1.1
			pt.local_coords = false
			pt.direction = Vector3.UP
			pt.spread = 40.0
			pt.initial_velocity_max = 0.8
			pt.gravity = Vector3.ZERO
			pt.scale_amount_min = 0.7
			pt.scale_amount_max = 1.9
			pt.mesh = Particles.soft_quad(1.0)
			pt.material_override = Particles.material(Color(1.0, 0.45, 0.12, 0.55), true)
			var g := Gradient.new()
			g.set_color(0, Color(1.0, 0.75, 0.35, 0.9))
			g.set_color(1, Color(0.25, 0.10, 0.06, 0.0))
			pt.color_ramp = g
			n.add_child(pt)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	n.global_position = p
	n.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	things.append([n, p, v, what, 0.0, size])


func _things_update(delta: float) -> void:
	for i in range(things.size() - 1, -1, -1):
		var e: Array = things[i]
		if not is_instance_valid(e[0]):
			things.remove_at(i)
			continue
		var n: MeshInstance3D = e[0]
		var p: Vector3 = e[1]
		var v: Vector3 = e[2]
		var u := p.normalized()
		e[4] = float(e[4]) + delta
		var what := str(e[3])
		if what == "flop":
			# on the ground: it flops back towards the sea
			var hop := absf(sin(float(e[4]) * 7.0 + p.x))
			n.global_position = u * (w.floor_radius(p) + 0.06 + hop * 0.22)
			n.rotate(u, delta * 3.0 * sin(float(e[4]) * 3.0))
			if out() and me().distance_to(p) < 1.2 and float(e[4]) > 0.4:
				var c := 12 * (es.planet_n + 1)
				Game.coins += c
				Game.changed.emit()
				w.play_sfx("squeak", 0.8)
				es.show_toast("Caught a flying fish:  +%d coins" % c, UI.GOLD)
				e[4] = 99.0
			if float(e[4]) > 9.0:
				n.queue_free()
				things.remove_at(i)
			continue
		v -= u * (9.0 if what != "bomb" else 7.0) * delta
		p += v * delta
		e[1] = p
		e[2] = v
		n.global_position = p
		n.rotate(Vector3(0.6, 0.3, 0.74).normalized(), delta * 6.0)
		var d := me().distance_to(p)
		if what != "bomb" and d < 0.9 and out():
			var roof := false
			if what == "fish":
				for o: Array in w.obstacles_near(me()):
					if (o[0] as Vector3).distance_to(me()) < float(o[1]) + 2.4:
						roof = true
			if not roof:
				strike(7.0 if what == "fish" else 24.0, v.normalized(), 1.5)
				if what == "fish":
					es.show_toast("Hit by a fish. That will be hard to explain.", UI.ORANGE)
		if p.length() < w.floor_radius(p) + 0.15:
			match what:
				"fish":
					e[3] = "flop"
					e[4] = 0.0
					if w.is_water(p):
						e[4] = 99.0
					w.play_sfx("splash", clampf(0.6 - d / 40.0, 0.06, 0.5))
				"rock":
					w.play_sfx("thud", clampf(1.0 - d / 25.0, 0.1, 0.9))
					es._cloud_dust(p, 0.5)
					n.queue_free()
					things.remove_at(i)
				_:
					_boom(p, d)
					n.queue_free()
					things.remove_at(i)


# ------------------------------------------------------------------ stampede
func _herd() -> void:
	var ids: Array = []
	for id: String in w.species_ids:
		var sp := Biomes.species(id)
		if str(sp["plan"]) in ["walker", "xeno"] and float(sp["size"]) >= 0.8 and str(sp.get("genes", {}).get("loc", "legs")) in ["legs", "radial"]:
			ids.append(id)
	if ids.is_empty():
		ids.append("capybara")
	# the big ones run in front
	ids.sort_custom(func(x: String, y: String) -> bool: return float(Biomes.species(x)["size"]) > float(Biomes.species(y)["size"]))
	ids = ids.slice(0, 4)
	ids.shuffle()
	var u := me().normalized()
	var side := u.cross(herd_d).normalized()
	var wide := 5.5 if es.pilot != null and es.pilot.inside else 11.0
	for i in 16:
		var a := Wildlife.new()
		w.add_child(a)
		var p := w.ground_point(me() - herd_d * randf_range(46.0, 74.0) + side * randf_range(-wide, wide))
		a.setup(str(ids[i % mini(ids.size(), 3)]), w, p, i * 7 + 3)
		a.set_process(false)
		a.moving = 1.0
		herd.append([a, randf_range(7.4, 9.4), randf_range(-0.05, 0.05), 0.0])
	w.play_sfx("trumpet", 0.8)


## Dust that towers over the horizon (the ground curves away quickly on a small planet: a cloud has
## to be tall to be seen)
func _dust_wall(u: Vector3, dist: float, wide: float) -> void:
	var g := w.ground_point(me() - herd_d * dist + u.cross(herd_d) * randf_range(-wide, wide))
	var gu := g.normalized()
	var drop := dist * dist / (2.0 * w.radius)
	var s := 2.2 + dist * 0.09
	Smoke.burst(w, g + gu * (s * 0.6 + drop * randf_range(0.55, 1.0)), s, Smoke.dust_color(w.pid), 9, 3.4, 0.9)


func _stampede(delta: float, u: Vector3) -> void:
	if not raging:
		es.shake = maxf(es.shake, 0.06 * k * (0.6 + 0.4 * sin(es.t * 9.0)))
		note = ""
		# dust on the horizon where they come from
		cd -= delta
		if cd <= 0.0:
			cd = 0.7
			_dust_wall(u, lerpf(46.0, 30.0, clampf(warn_t / 30.0, 0.0, 1.0)), 16.0)
		return
	var near := 999.0
	var alive := false
	for h: Array in herd:
		if not is_instance_valid(h[0]):
			continue
		var a: Wildlife = h[0]
		alive = true
		var p := a.position
		var pu := p.normalized()
		# straight ahead, around trees and rocks
		var dirv := herd_d.rotated(pu, float(h[2]))
		dirv = (dirv - pu * dirv.dot(pu)).normalized()
		var sd := pu.cross(dirv)
		for o: Array in w.obstacles_near(p + dirv * 2.5):
			var v := (o[0] as Vector3) - p
			var ah := v.dot(dirv)
			var lat := v.dot(sd)
			if ah > 0.0 and ah < 5.0 and absf(lat) < float(o[1]) + a.size * 0.8 and float(o[1]) > 0.18:
				h[3] = lerpf(float(h[3]), -signf(lat) * 1.1, minf(1.0, delta * 8.0))
		h[3] = lerpf(float(h[3]), 0.0, minf(1.0, delta * 1.4))
		var mv := (dirv + sd * float(h[3])).normalized()
		p += mv * float(h[1]) * delta
		pu = p.normalized()
		# the capsule is in the way: they leap right over it
		var cv := es.capsule.position - p
		var al := -cv.dot(mv)
		var hop := 0.0
		if es.pilot != null and es.pilot.inside and cv.length() < 16.0 and absf(al) < 6.5:
			hop = 1.0 - al * al / 42.25
		a.position = pu * (w.floor_radius(p) + hop * (3.1 + a.size * 0.5))
		a.basis = Basis(pu.cross(mv).normalized(), pu, mv).orthonormalized() * Basis.from_scale(a.basis.get_scale())
		if hop > 0.0:
			a.basis = Basis(mv.cross(pu).normalized(), -al / 6.5 * 0.55) * a.basis
		a.t += delta
		a.moving = 1.0
		a.vel_now = mv * float(h[1])
		a._animate_fauna(delta)
		var d := me().distance_to(p)
		near = minf(near, d)
		if d < a.size * 0.75 + 0.55 and out():
			# up on a rock they can't reach you
			if me().length() < p.length() + a.size * 0.8:
				strike(26.0, (mv + (me() - p).normalized() * 0.6).normalized(), 4.5)
		if d > 85.0 and (p - me()).dot(herd_d) > 0.0:
			a.queue_free()
	es.shake = maxf(es.shake, clampf(0.36 - near * 0.012, 0.0, 0.34))
	cd -= delta
	if cd <= 0.0 and alive and near < 60.0:
		cd = 0.28
		for h2: Array in herd:
			if is_instance_valid(h2[0]) and randf() < 0.16:
				es._cloud_dust((h2[0] as Node3D).position, 0.9)
	cd2 -= delta
	if cd2 <= 0.0 and alive and t < 9.0:
		# the cloud they drag along
		cd2 = 0.45
		_dust_wall(u, maxf(6.0, near + 9.0), 9.0)
	note = "they are %d m away" % int(near) if near < 900.0 else "the ground is quiet again"
	if t > 9.0 and near > 60.0:
		es.hz_left = minf(es.hz_left, 1.5)


# ------------------------------------------------------------------ eruption
func _volcano(p: Vector3) -> void:
	var u := p.normalized()
	var v := w.ground_point(p + _ahead(0.45) * minf(95.0, w.radius * 0.55))
	plume = Node3D.new()
	root.add_child(plume)
	plume.global_transform = Transform3D(SphereTerrain.surface_basis(v.normalized(), 0.0), v)
	var cone := _node(Minerals.make(w.rng, "fumarole", false, 1.0), Minerals.material("fumarole", 900.0, Color("#3a1c10"), true), plume)
	cone.scale = Vector3(34.0, 26.0, 34.0)
	var smoke := _node(_tube(6.0, 34.0, 130.0, 32, 1.3), _mat(JET, {"c1": Color("#3a3234"), "speed": 0.32, "twist": 0.35, "hot": 0.9}), plume)
	smoke.position.y = 22.0
	smoke.name = "smoke"
	var fire := _node(_tube(2.6, 10.0, 46.0, 24, 1.5), _mat(JET, {"c1": Color("#ff7a20"), "speed": 1.8, "hot": 1.0}), plume)
	fire.position.y = 20.0
	fire.name = "fire"
	fire.scale = Vector3(1, 0.02, 1)
	var l := OmniLight3D.new()
	l.light_color = Color("#ff6a20")
	l.omni_range = 120.0
	l.light_energy = 0.0
	l.position.y = 40.0
	l.name = "glow"
	plume.add_child(l)


func _eruption(delta: float, u: Vector3) -> void:
	es.shake = maxf(es.shake, (0.05 + 0.07 * absf(sin(es.t * 2.3))) * k)
	var smoke := plume.get_node("smoke") as MeshInstance3D
	var fire := plume.get_node("fire") as MeshInstance3D
	(smoke.material_override as ShaderMaterial).set_shader_parameter("amount", clampf(0.3 + k, 0.0, 1.0))
	(smoke.material_override as ShaderMaterial).set_shader_parameter("day", clampf(w.daylight, 0.2, 1.0))
	fire.scale.y = lerpf(fire.scale.y, (0.75 + 0.35 * sin(es.t * 3.1)) if raging else 0.12, minf(1.0, delta * 2.0))
	(plume.get_node("glow") as OmniLight3D).light_energy = (5.0 + 2.0 * sin(es.t * 7.0)) * k
	if not raging:
		return
	cd -= delta
	if cd <= 0.0 and es.hz_left > 3.0:
		cd = randf_range(0.8, 1.5)
		var b := SphereTerrain.surface_basis(u, randf() * TAU)
		var near := randf() < 0.55
		var p := w.ground_point(me() + (w.player_velocity() * 1.8 + b.x * randf_range(0.0, 3.0) if near and out() else b.x * randf_range(6.0, 40.0)))
		if p.distance_to(es.capsule.position) < 4.0:
			return
		var fl := 2.3
		_mark(p, 2.7, fl, Color("#eb6c20"), "spot")
		# thrown from the mountain so that it lands exactly there
		var from := plume.global_position + plume.global_basis.y.normalized() * 34.0
		var v := (p - from) / fl + p.normalized() * 7.0 * fl * 0.5
		_throw(from, v, "bomb", randf_range(0.45, 0.85))


func _boom(p: Vector3, d: float) -> void:
	var u := p.normalized()
	w.play_sfx("thud", clampf(1.3 - d / 40.0, 0.1, 1.0))
	Effects.sparks(w, p + u * 0.4, u, 2.0)
	Effects.sparks(w, p + u * 0.6, (u + SphereTerrain.surface_basis(u, randf() * TAU).x).normalized(), 1.6)
	es._cloud_dust(p, 1.0)
	es.shake = maxf(es.shake, clampf(0.55 - d * 0.03, 0.0, 0.5))
	# a puddle of lava that cools down
	var q := _node(WorldProps.sphere(1.0, 18, 8, false), _mat(BOMB))
	q.transform = Transform3D(SphereTerrain.surface_basis(u, randf() * TAU) * Basis.from_scale(Vector3(1.5, 0.14, 1.2)), p)
	var tw := q.create_tween()
	tw.tween_method(func(h: float): (q.material_override as ShaderMaterial).set_shader_parameter("heat", h), 1.0, 0.0, 7.0)
	tw.tween_property(q, "scale", Vector3(1.2, 0.01, 1.0), 1.5)
	tw.tween_callback(q.queue_free)
	if d < 2.9 and out():
		strike(30.0, (me() - p).normalized(), 5.0)


# ------------------------------------------------------------------ ball lightning
func _ball() -> void:
	var u := me().normalized()
	var p := me() + SphereTerrain.surface_basis(u, randf() * TAU).x * randf_range(16.0, 36.0) + u * randf_range(8.0, 16.0)
	if es.pilot != null and es.pilot.inside and randf() < 0.75:
		p = me() + _ahead(0.7) * randf_range(9.0, 26.0) + u * randf_range(2.2, 6.5)       # (in view from the seat)
	var n := _node(WorldProps.sphere(1.0, 24, 14, false), _mat(BALL))
	var s := randf_range(0.65, 1.05)
	n.scale = Vector3.ONE * s
	n.global_position = p
	if balls.size() < 3:
		var l := OmniLight3D.new()
		l.light_color = Color("#8fb0ff")
		l.omni_range = 11.0
		l.light_energy = 2.2
		n.add_child(l)
	balls.append([n, Vector3.ZERO, randf() * TAU, 0.0])


func _balls_update(delta: float, _u: Vector3) -> void:
	if not raging:
		note = ""
		return
	var sp := es.explorer.speed() if es.riding == null else 6.0
	var moving := clampf((sp - Explorer.SNEAK * 0.6) / 2.6, 0.0, 1.0) if out() else 0.0
	var nd := 99.0
	for e: Array in balls:
		if not is_instance_valid(e[0]):
			continue
		var n: MeshInstance3D = e[0]
		var p := n.global_position
		var pu := p.normalized()
		var to := me() + me().normalized() * 0.7 - p
		var d := to.length()
		nd = minf(nd, d)
		# it feels movement: the faster you are, the harder it hunts; if you freeze it loses you
		e[3] = move_toward(float(e[3]), moving if d < 34.0 else 0.25, delta * (1.6 if moving > float(e[3]) else 0.75))
		var hunt: float = e[3]
		var drift := SphereTerrain.surface_basis(pu, float(e[2]) + es.t * 0.25).x
		var v := drift * 1.5 * (1.0 - hunt) + to.normalized() * (0.4 + 5.0 * hunt) * step_k(hunt)
		var h := p.length() - w.floor_radius(p)
		v += pu * clampf((0.9 + 1.6 * (1.0 - hunt)) - h, -2.0, 2.0) * 1.2
		if es.pilot != null and es.pilot.inside:
			# curious: they dance in front of the window, and now and then one comes up to the glass
			var ph: float = e[2]
			var cu := es.capsule.position.normalized()
			var far := 5.0 + 13.0 * absf(sin(es.t * 0.13 + ph * 3.0))
			var dir := es.capsule.heading.rotated(cu, 0.62 * sin(es.t * 0.21 + ph * 2.0))
			var spot := es.pilot.ck.global_position + dir * far + cu * (far * (0.10 + 0.13 * sin(es.t * 0.37 + ph * 5.0)))
			v = ((spot - p) * 0.8).limit_length(7.0)
		e[1] = (e[1] as Vector3).lerp(v, minf(1.0, delta * 1.8))
		n.global_position = p + (e[1] as Vector3) * delta
		(n.material_override as ShaderMaterial).set_shader_parameter("hot", hunt)
		if d < 1.05 and out() and hit_cd <= 0.0:
			w.play_sfx("thunder", 0.9)
			es.hurt_flash.color.a = 0.6
			strike(24.0, to.normalized(), 4.0)
			es._bolt(w.ground_point(me()))
			n.global_position = me() + SphereTerrain.surface_basis(pu, randf() * TAU).x * 30.0 + pu * 12.0
			e[3] = 0.0
	note = ("don't move - it is right next to you" if nd < 6.0 else "nearest: %d m" % int(nd))


static func step_k(h: float) -> float:
	return smoothstep(0.08, 0.35, h)


# ------------------------------------------------------------------ solar flare
func _flare(delta: float) -> void:
	var e := (2.4 + 0.5 * sin(es.t * 5.0)) if raging else 1.0 + 0.5 * k * (0.5 + 0.5 * sin(es.t * 2.0))
	flare_k = lerpf(flare_k, e, minf(1.0, delta * 1.5))
	if raging and es.hz_left < 3.0:
		flare_k = lerpf(flare_k, 1.0, minf(1.0, delta * 2.0))
	w.flare_k = flare_k
	w.env.tonemap_exposure = 1.15 * lerpf(1.0, 1.22, clampf(flare_k - 1.0, 0.0, 1.0))
	# the whole sky answers: green curtains first, red ones when it burns
	var u := me().normalized()
	const AR := 130.0
	var far := minf(AR, w.radius * 0.95)
	var drop := w.radius - sqrt(maxf(1.0, w.radius * w.radius - far * far))
	aurora.global_transform = Transform3D(SphereTerrain.surface_basis(u, 0.0) * Basis.from_scale(Vector3(AR, 105.0 + drop, AR)), u * (w.floor_radius(me()) - drop - 4.0))
	var m := aurora.material_override as ShaderMaterial
	m.set_shader_parameter("amount", smoothstep(0.0, 4.0, warn_t) * (0.55 + 0.45 * k))
	m.set_shader_parameter("heat", clampf((flare_k - 1.2) / 1.1, 0.0, 1.0))


var flare_k := 1.0
