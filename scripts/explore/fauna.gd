class_name Fauna
extends RefCounted
## The sculpted animals (Dec 23): loads a species' model (art/fauna, see FaunaModel), builds an
## animal from it - one skin on a skeleton, fur near the camera - and moves its bones.

const DIR := "res://art/fauna/"
static var _models := {}             # "id|variant" -> FaunaModel or null
static var _asked := {}              # paths being loaded in the background
static var _skins := {}              # model -> Skin
static var _mats := {}               # model -> [skin material, see-through material]
static var _all: Array = []
static var _sh: Shader = null
static var _sh_clear: Shader = null
static var _sh_coat: Shader = null
static var _night := 0.0

## Skin, fur, horn, eyes, glowing parts - one material. The vertices say what they are
## (UV.x = kind, UV.y = gloss / glow / place along the hair), CUSTOM0 is the
## place in the resting body, so the surface pattern stays on the skin when the animal moves.
const HIDE := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform float tile = 6.0;
uniform float bump = 1.0;
uniform float tone = 0.6;
uniform float rough = 0.85;
uniform float spec = 0.35;
uniform float sheen = 0.35;
uniform float night = 0.0;
varying vec3 rp;
varying vec4 kd;       // horn, wet, glow, hair
varying vec3 ke;       // rock, plant, feather
varying float par;
varying vec3 mn;
void vertex() {
	rp = CUSTOM0.xyz;
	float k = floor(UV.x + 0.5);
	par = UV.y;
	kd = vec4(k == 1.0 ? 1.0 : 0.0, k == 2.0 ? 1.0 : 0.0, k == 4.0 ? 1.0 : 0.0, k == 7.0 ? 1.0 : 0.0);
	ke = vec3(k == 3.0 ? 1.0 : 0.0, k == 5.0 ? 1.0 : 0.0, k == 6.0 ? 1.0 : 0.0);
	mn = NORMAL;
	if (k == 7.0) {
		// the tips of the hairs stir a little
		VERTEX += vec3(sin(TIME * 1.7 + rp.z * 9.0), 0.0, cos(TIME * 1.3 + rp.x * 11.0)) * par * par * 0.0035;
	}
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.8));
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.86 + 0.14 * kd.z);      // (nothing in nature is quite that colourful)
	float ao = COLOR.a;
	float skin = clamp(1.0 - kd.x * 0.75 - kd.y - kd.z * 0.6 - kd.w - ke.y * 0.4 - ke.z * 0.5, 0.0, 1.0);
	float dist = -VERTEX.z;
	float near = smoothstep(13.0, 4.0, dist) * skin;
	// (hairs, feathers and leaves are lit like the skin under them, from both sides)
	vec3 n = normalize(NORMAL) * (FRONT_FACING ? 1.0 : mix(1.0, -1.0, step(0.5, kd.w + ke.z)));
	if (near > 0.01) {
		vec3 w = pow(abs(normalize(mn)), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec4 a = texture(detail, rp.yz * tile);
		vec4 b = texture(detail, rp.xz * tile);
		vec4 c = texture(detail, rp.xy * tile);
		float t = a.b * w.x + b.b * w.y + c.b * w.z;
		vec2 da = (a.xy - 0.5) * w.x, db = (b.xy - 0.5) * w.y, dc = (c.xy - 0.5) * w.z;
		vec3 dn = vec3(db.x + dc.x, da.x + dc.y, da.y + db.y) * 2.0 * bump * near;
		n = normalize(n + (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * dn, 0.0)).xyz);
		base *= mix(1.0, 0.35 + 1.3 * t, tone * near);
	}
	float f = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	base *= 1.0 + sheen * f * f * f * skin;
	NORMAL = n;
	ALBEDO = base * mix(0.74 + 0.26 * ao, 1.0, kd.z);
	AO = mix(ao, 1.0, kd.z);
	AO_LIGHT_AFFECT = 0.25;
	float gloss = par * (1.0 - kd.z) * (1.0 - kd.w);
	ROUGHNESS = clamp(mix(rough, 1.0 - gloss, clamp(kd.x + kd.y + ke.x, 0.0, 1.0)) + kd.w * 0.1, 0.06, 1.0);
	SPECULAR = mix(spec, 0.65, clamp(kd.x * 0.6 + kd.y, 0.0, 1.0)) * (1.0 - kd.w * 0.6);
	EMISSION = base * kd.z * par * 5.0 * (0.38 + 0.92 * night);
}
"""

## (Dec 26) A coat of long coarse hair (the capybara): locks of strands (strands.png) that lie on the skin,
## with the shine of real hair - a bright band across the strands that wanders over the body as it moves
const COAT := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D strands : repeat_disable, filter_linear_mipmap_anisotropic;
uniform float night = 0.0;
varying vec3 rp;
varying float side;
varying vec3 run;
void vertex() {
	rp = CUSTOM0.xyz;
	VERTEX += vec3(sin(TIME * 1.7 + rp.z * 9.0), 0.0, cos(TIME * 1.3 + rp.x * 11.0)) * UV.y * UV.y * 0.0030;
}
void fragment() {
	vec4 s = texture(strands, UV);
	float far = clamp((-VERTEX.z - 2.0) * 0.12, 0.0, 0.7);
	ALPHA = s.a * (1.0 + far) ;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 base = pow(COLOR.rgb, vec3(1.8));
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.72);
	base *= 0.16 + 1.75 * s.r;
	base = mix(base, vec3(dot(base, vec3(0.33))) * vec3(1.75, 1.45, 1.15) + 0.012, s.b * 0.34);
	// which way the strands run here, and how each of them is rounded
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 along = normalize(dx * dFdy(UV.x) - dy * dFdx(UV.x) + vec3(1e-7));
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);       // (a hair lies on the skin whichever way it is wound: no black specks)
	vec3 across = normalize(cross(along, n));
	run = normalize(cross(n, across));
	n = normalize(n + across * (s.g - 0.5) * 0.9);
	NORMAL = n;
	ALBEDO = base * (0.40 + 0.60 * COLOR.a) * (0.72 + 0.28 * smoothstep(0.0, 0.5, UV.y));
	side = s.r;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = 1.0;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(nl * 0.86 + 0.14, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float th = dot(run, h);
	float sh = sqrt(max(0.0, 1.0 - th * th));
	SPECULAR_LIGHT += (vec3(0.18) + ALBEDO * 3.0) * (pow(sh, 80.0) * 0.060 * side + pow(sh, 12.0) * 0.022) * clamp(nl * 1.6, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR;
}
"""

## Wings, jelly, gas sacs, membranes: thin and see-through, clearer where you look straight at them
const CLEAR := """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque, shadows_disabled;
uniform float night = 0.0;
varying float par;
void vertex() {
	par = UV.y;
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.8));
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.80);
	float f = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = base * (0.72 + 0.5 * f);
	ALPHA = clamp(COLOR.a * (0.34 + 1.2 * f * f), 0.0, 0.94);
	ROUGHNESS = 0.16;
	SPECULAR = 0.6;
	EMISSION = base * (par * 5.0 * (0.3 + 0.9 * night) + 0.05 + 0.16 * f * f);
}
"""

const COVERS := {           # bump, tone, rough, spec, sheen, picture repeats per metre of body
	"fur": [0.42, 0.40, 0.94, 0.18, 0.55, 5.0], "coarse": [0.75, 0.80, 0.88, 0.22, 0.45, 5.0], "scales": [1.0, 0.75, 0.55, 0.45, 0.15, 6.0], "hide": [0.9, 0.6, 0.78, 0.3, 0.25, 4.0],
	"chitin": [0.7, 0.5, 0.36, 0.6, 0.1, 4.0], "feather": [0.8, 0.7, 0.8, 0.25, 0.3, 5.0], "slime": [0.55, 0.5, 0.24, 0.6, 0.2, 5.0],
	"stone": [1.1, 0.85, 0.92, 0.2, 0.0, 3.0]}


static func has(id: String) -> bool:
	return model(id, 0) != null


## (Dec 26) The living capybara has a sculpt of its own, measured on photographs, with a real coat; the
## fusion creatures keep the parts they were built (and filmed) with
const WILD := {"capybara": "capybara_real"}


static func wild(id: String, variant: int) -> FaunaModel:
	return model(str(WILD.get(id, id)), variant)


## Are these animals read already? (asking for one that is still being read would wait for it)
static func here(ids: Array) -> bool:
	for id0: String in ids:
		var path := DIR + str(WILD.get(id0, id0)) + ".res"
		if _asked.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


static func model(id: String, variant: int) -> FaunaModel:
	var key := "%s|%d" % [id, variant]
	if _models.has(key):
		return _models[key]
	var path := DIR + (id if variant == 0 else "%s_v%d" % [id, variant]) + ".res"
	var m: FaunaModel = null
	if _asked.has(path):
		m = ResourceLoader.load_threaded_get(path) as FaunaModel
		_asked.erase(path)
	elif ResourceLoader.exists(path):
		m = load(path) as FaunaModel
	elif variant > 0:
		m = model(id, 0)
	_models[key] = m
	return m


## Loads the models of a planet's animals in the background (called when the planet starts to
## load; they are ready when the animals are placed). Models of planets left long ago are let go.
static func preload_ids(ids: Array) -> void:
	if _models.size() > 90:
		_models.clear()
		_skins.clear()
		_mats.clear()
		_all.clear()
	for id0: String in ids:
		var id := str(WILD.get(id0, id0))
		for v in int(Biomes.species(id0).get("variants", 1)):
			var path := DIR + (id if v == 0 else "%s_v%d" % [id, v]) + ".res"
			if not _models.has("%s|%d" % [id, v]) and not _asked.has(path) and ResourceLoader.exists(path):
				if ResourceLoader.load_threaded_request(path) == OK:
					_asked[path] = true


static func set_night(n: float) -> void:
	if absf(n - _night) < 0.02 and not (n == 0.0 and _night > 0.0):
		return
	_night = n
	for m: ShaderMaterial in _all:
		m.set_shader_parameter("night", n)


static func _materials(m: FaunaModel) -> Array:
	if _mats.has(m):
		return _mats[m]
	if _sh == null:
		_sh = ShaderStore.of(HIDE)
		_sh_clear = ShaderStore.of(CLEAR)
	var c: Array = COVERS.get(m.cover, COVERS["fur"])
	var a := ShaderMaterial.new()
	a.shader = _sh
	a.set_shader_parameter("detail", load(DIR + m.cover + ".png"))
	a.set_shader_parameter("bump", c[0])
	a.set_shader_parameter("tone", c[1])
	a.set_shader_parameter("rough", c[2])
	a.set_shader_parameter("spec", c[3])
	a.set_shader_parameter("sheen", c[4])
	a.set_shader_parameter("tile", float(c[5]) * m.tile)
	a.set_shader_parameter("night", _night)
	var b: ShaderMaterial = null
	if m.clear != null:
		b = ShaderMaterial.new()
		b.shader = _sh_clear
		b.set_shader_parameter("night", _night)
		_all.append(b)
	_all.append(a)
	var coat: ShaderMaterial = null
	if m.meta.has("coat"):
		if _sh_coat == null:
			_sh_coat = ShaderStore.of(COAT)
		coat = ShaderMaterial.new()
		coat.shader = _sh_coat
		coat.set_shader_parameter("strands", load(DIR + "strands.png"))
	_mats[m] = [a, b, coat]
	return _mats[m]


## Builds the animal's skeleton and meshes under `parent` (the Wildlife's bob node)
static func build(m: FaunaModel, parent: Node3D, size: float, far := false) -> Skeleton3D:
	var sk := Skeleton3D.new()
	var n := m.bone_names.size()
	for i in n:
		sk.add_bone(m.bone_names[i])
	for i in n:
		var p := m.bone_parents[i]
		if p >= 0:
			sk.set_bone_parent(i, p)
		var rest := Transform3D(Basis.IDENTITY, m.bone_pos[i] - (m.bone_pos[p] if p >= 0 else Vector3.ZERO))
		sk.set_bone_rest(i, rest)
		sk.set_bone_pose_position(i, rest.origin)
	var skin: Skin = _skins.get(m)
	if skin == null:
		skin = Skin.new()
		for i in n:
			skin.add_bind(i, Transform3D(Basis.IDENTITY, -m.bone_pos[i]))
		_skins[m] = skin
	parent.add_child(sk)
	var mats := _materials(m)
	for k: int in (5 if far else 3):
		var mesh: ArrayMesh = [m.solid, m.fur, m.clear, m.fur_mid, m.fur_far][k]
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = ["solid", "fur", "clear", "fur_mid", "fur_far"][k]
		mi.mesh = mesh
		mi.skin = skin
		mi.material_override = mats[1] if k == 2 else (mats[2] if k in [1, 3, 4] and mats[2] != null else mats[0])
		if k > 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
	if m.meta.has("light"):
		var lt: Array = m.meta["light"]
		var light := OmniLight3D.new()
		light.light_color = Color(str(lt[0]))
		light.light_energy = float(lt[1])
		light.omni_range = 5.0
		light.position = Vector3(0, size * 0.2, 0)
		parent.add_child(light)
	return sk


## Moves the bones. Every entry of `osc`: [bone, axis, amount (rad), speed, phase, mode]
##   0 always          1 with the steps         2 beating wings (faster when moving)
##   3 only standing   4 head down to graze     5 lifting a foot with the steps
##   6 swimming        7 lying down             8 in the middle of a hop
##   9 look around             10 sitting on its haunches (capybaras)
static func animate(w: Wildlife, delta: float) -> void:
	var m := w.fauna
	var sk := w.skel
	var t := w.t
	var mv := w.moving
	var still := 1.0 - mv
	# the steps fit the way really covered: no sliding feet
	var stride := float(m.meta.get("stride", 0.5))
	w.gait_t += delta * clampf(w.pace_now() / maxf(stride, 0.02) * TAU, 0.0, 17.0)
	var g := w.gait_t
	if w.out_of_sight():
		return
	w.graze_k = move_toward(w.graze_k, still if w.idle_mode == "graze" else 0.0, delta * 0.9)
	w.look_k = move_toward(w.look_k, still if w.idle_mode in ["look", ""] else 0.0, delta * 0.9)
	w.rest_k = move_toward(w.rest_k, still if w.idle_mode == "rest" and w.swim_k < 0.3 else 0.0, delta * 0.7)
	if w.rest_k < 0.02 and m.meta.has("sit"):
		w.sits = int(t * 0.11 + w.gait_t) % 2 == 0          # (this time it sits, the next time it lies down)
	var hopk := sin(w.hop * PI) if w.hop > 0.0 else 0.0
	if m.groups.is_empty():
		_sort_osc(m)
	# (each kind of movement is only worked out while it happens)
	var ks: Array = [1.0, mv, 1.0, still, w.graze_k, mv, 0.45 + 0.55 * mv, 0.0 if w.sits else w.rest_k, hopk, w.look_k, w.rest_k if w.sits else 0.0]
	var q: Array[Quaternion] = []
	q.resize(m.bone_names.size())
	q.fill(Quaternion.IDENTITY)
	for mode in 11:
		var k: float = ks[mode]
		var grp: Array = m.groups[mode]
		if k < 0.004 or grp.is_empty():
			continue
		var tt := g if mode == 1 or mode == 5 else t
		for o: Array in grp:
			var a: float = o[2]
			match mode:
				4: a *= k * (1.0 + 0.10 * sin(t * 6.0) * float(o[3]))
				5: a *= maxf(0.0, sin(tt * float(o[3]) + float(o[4]))) * k
				7, 8, 10: a *= k
				_: a *= sin(tt * float(o[3]) + float(o[4])) * k
			var b: int = o[0]
			q[b] = q[b] * Quaternion(o[1], a)
	for b2: int in m.moving_bones:
		sk.set_bone_pose_rotation(b2, q[b2])


static func _sort_osc(m: FaunaModel) -> void:
	for i in 11:
		m.groups.append([])
	var seen := {}
	for o: Array in m.osc:
		(m.groups[clampi(int(o[5]), 0, 10)] as Array).append(o)
		seen[int(o[0])] = true
	for b: int in seen:
		if b > 0:
			m.moving_bones.append(b)
	m.moving_bones.sort()
