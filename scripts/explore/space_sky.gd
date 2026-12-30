class_name SpaceSky
extends Node3D
## What you see of the rest of the solar system from the planet you are on (sky only - you
## can't fly there directly; travel goes through the ship / the planet list):
##  - every other planet as a light, cheap stand-in (one sphere with a baked picture of its real
##    ground, sea, lava, clouds, a lit day side and a dark night side, an air glow on the rim),
##    at its real system position
##  - the sun (at its real position and size)
##  - the stars, turning together with everything else as the planet turns
## Far stand-ins are drawn at most CAP metres away (moved closer and made smaller by the same
## factor: they look exactly the same, but stay inside the camera's range).
## The pictures are baked once per game session from each planet's real terrain (a few rows per
## frame, nothing stalls); until then the planet's colour is used.

const CAP := 4200.0
static var _next_bake_ms := 0
const TEX_W := 128
const TEX_H := 64
static var TEX := {}             # planet n -> ImageTexture (baked pictures, kept for the session)
static var _bake_queue: Array = []
static var _baking := {}          # {n, terrain, img, row}

var world: SphereWorld
var active := 0
var bodies := {}                  # n -> MeshInstance3D
var sky_mat: ShaderMaterial
var checked := false
var turn := 0
var _last_v := Vector3.ZERO

const CLOUDS := {"voltara": [Color(0.16, 0.15, 0.3), 0.6], "aquora": [Color(1, 1, 1), 0.35],
	"verdis": [Color(1, 1, 1), 0.3], "glacia": [Color(0.92, 0.95, 1.0), 0.35],
	"mycelia": [Color(0.45, 0.32, 0.55), 0.35], "ferrum": [Color(0.25, 0.12, 0.08), 0.4]}


func setup(w: SphereWorld) -> void:
	world = w
	active = Game.planet_index(w.pid)
	var shader := ShaderStore.of(BODY_SHADER)
	for n in SolarSystem.ORBITS.size():
		if n == active:
			continue
		var pid: String = Game.planet(n)["id"]
		var b := Biomes.get_biome(pid)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 64
		sm.rings = 32
		mi.mesh = sm
		var m := ShaderMaterial.new()
		m.shader = shader
		var pc: Color = Game.planet(n)["color"]
		m.set_shader_parameter("base_col", pc)
		var cl: Array = CLOUDS.get(pid, [Color.WHITE, 0.0])
		m.set_shader_parameter("cloud", Color(cl[0], float(cl[1])))
		m.set_shader_parameter("atmo", Color(b.get("sky_horizon", Color(0.6, 0.7, 1.0)), 0.0 if pid == "pebble" else 0.9))
		m.set_shader_parameter("seed", float(n) * 7.3)
		if TEX.has(n):
			m.set_shader_parameter("tex", TEX[n])
			m.set_shader_parameter("has_tex", 1.0)
		elif not (n in _bake_queue):
			_bake_queue.append(n)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		bodies[n] = mi
	# this planet's own picture too (you will see it from the next planet)
	if not TEX.has(active) and not (active in _bake_queue):
		_bake_queue.append(active)
	# the stars: a sky that turns with the system
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = ShaderStore.of(SKY_SHADER)
	sky_mat.set_shader_parameter("stars", w._star_texture())
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	w.env.sky = sky
	# the old decorative sun: now placed at the real sun's position and size
	update_now()


func update_now() -> void:
	var q := SolarSystem.frame(world)
	var me := SolarSystem.position(active)
	var cam := world.viewer if world.viewer.length() > 1.0 else world.landing_dir * world.radius
	if not checked:
		checked = true
		var err := (q * (-me).normalized() - world.sun_dir).length()
		print("SPACE frame check %s: sun direction error %.6f (should be ~0)" % [world.pid, err])
	for n: int in bodies:
		var mi: MeshInstance3D = bodies[n]
		var p := q * (SolarSystem.position(n) - me)
		var r := SolarSystem.radius(n)
		var rot := q * SolarSystem.frame_for(n, SolarSystem.saved_phase(n)).inverse()
		var rel := p - cam
		var d := rel.length()
		var k := 1.0
		if d > CAP:
			k = CAP / d
		mi.transform = Transform3D(rot.scaled(Vector3.ONE * r * k), cam + rel * k)
		var m := mi.material_override as ShaderMaterial
		# light comes from the sun (system centre)
		m.set_shader_parameter("sun_dir", (q * (-SolarSystem.position(n))).normalized())
	_place_sun(q, me, cam)
	# stars: the sky turns with the planet (system direction of every view direction)
	sky_mat.set_shader_parameter("rot", q.inverse())
	# (Dec 24) in daylight the stars go out before the capsule is down in the clouds
	# (from where the camera really is: `viewer` rests while you fly away)
	var eye := cam
	var ac := world.get_viewport().get_camera_3d()
	if ac != null and ac.global_position.length() > 1.0:
		eye = ac.global_position
	var up := eye.normalized()
	var day := smoothstep(-0.20, 0.16, up.dot(world.sun_dir))
	var high := smoothstep(62.0, 125.0, eye.length() - world.radius)
	sky_mat.set_shader_parameter("star_k", 1.0 if world.pid == "pebble" else 1.0 - day * (1.0 - high))
	# (behind the shell of air lies its own colour: through the hair-thin gaps between its triangles a
	# line of black dots shone through)
	var air := Color(world.biome["sky_top"]).lerp(Color(world.biome["sky_horizon"]), 0.45).srgb_to_linear()
	sky_mat.set_shader_parameter("air", Vector3(air.r, air.g, air.b) * day)
	_light_from_sky(up, high)


## The sun at its real place and size. (Dec 30: in every picture. SphereWorld also put it at 2000 m, and with
## the rest in _update_frame the two took turns: it jumped between two sizes)
func _place_sun(q: Basis, me: Vector3, cam: Vector3) -> void:
	var srel := q * (-me) - cam
	var sk := minf(1.0, CAP / srel.length())
	world.sun_disk.position = cam + srel * sk
	world.sun_disk.scale = Vector3.ONE * SolarSystem.SUN_RADIUS * sk


## (Dec 26) The light that comes from all sides is no longer one colour: blue from above, bright from the
## horizon, the colour of the ground from below - and glass, metal and wet things mirror it
func _light_from_sky(up: Vector3, high: float, paint := true) -> void:
	var b := world.biome
	var top := Color(b["sky_top"]).srgb_to_linear()
	var hor := Color(b["sky_horizon"]).srgb_to_linear()
	var lamp := world.sun.light_color.srgb_to_linear()
	var gloom := smoothstep(0.35, 0.75, world.weather.dark) if world.weather != null else 0.0
	var day := world.daylight
	var land: Color = Color(b.get("ground_horizon", Color(0.4, 0.4, 0.4))).srgb_to_linear()
	var zs: Array = world.terrain.zones[0]
	land = Color(zs[1]).srgb_to_linear().lerp(land, 0.4)
	var lit := (0.85 * (1.0 - gloom * 0.6) * day + 0.03)
	if paint:
		for e: Array in [["sk_up", up], ["sk_sun", world.sun_dir], ["sk_top", Vector3(top.r, top.g, top.b)], ["sk_hor", Vector3(hor.r, hor.g, hor.b)],
				["sk_ground", Vector3(land.r, land.g, land.b) * lit], ["sk_lamp", Vector3(lamp.r, lamp.g, lamp.b) * (1.0 - gloom)], ["sk_gloom", gloom]]:
			sky_mat.set_shader_parameter(e[0], e[1])
	# how bright that picture is on a level place, against how bright it was meant to be: the same light on
	# average, only no longer from everywhere alike
	var sm := up.dot(world.sun_dir)
	var dy := smoothstep(-0.20, 0.16, sm)
	var c := (top * 0.95).lerp(hor * 1.25, 0.30)
	var lum := (c.r * 0.30 + c.g * 0.55 + c.b * 0.15) * lerpf(1.0, 0.55, gloom * 0.85) * dy + (0.025 + (top.r * 0.3 + top.g * 0.55 + top.b * 0.15) * 0.05) * (1.0 - dy) + 0.05 * dy
	var old := world.amb_c.srgb_to_linear()
	var want := (old.r * 0.30 + old.g * 0.55 + old.b * 0.15) * (world.cur_ambient * 1.12 + world.flash_k)
	var k := want / maxf(lum, 0.004) if world.underwater <= 0.0 else 0.0
	var part := 0.0 if world.underwater > 0.0 or world.occupied else 0.75 * (1.0 - high)
	world.env.fog_aerial_perspective = part * 0.87
	world.env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.env.ambient_light_sky_contribution = part
	world.env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if part > 0.0:
		world.env.ambient_light_energy = k
		var f := (world.cur_ambient + world.flash_k) / maxf(k, 0.0001)
		world.env.ambient_light_color = Color(old.r * f, old.g * f, old.b * f).linear_to_srgb()
	else:
		world.env.ambient_light_energy = world.cur_ambient + world.flash_k


func _process(_delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(_delta)
	Prof.add("space_sky", _pt)


func _update_frame(_delta: float) -> void:
	if world == null:
		return
	# (Dec 26: down on the ground nothing up there moves by a pixel within a few pictures)
	turn += 1
	var v := world.viewer
	if turn % 5 != 0 and v.length() > 1.0 and v.length() < world.radius + 25.0 and _last_v.distance_to(v) < 3.0:
		_light_from_sky(v.normalized(), 0.0, false)
		_place_sun(SolarSystem.frame(world), SolarSystem.position(active), v)
	else:
		_last_v = v
		update_now()
	_bake_step()


# ================================================================== baked planet pictures
func _bake_step() -> void:
	if _baking.is_empty():
		if _bake_queue.is_empty():
			return
		var n: int = _bake_queue.pop_front()
		if TEX.has(n):
			return
		var pid: String = Game.planet(n)["id"]
		var b := Biomes.get_biome(pid)
		var rad := float(b.get("radius", 110.0)) * SphereTerrain.WORLD_SCALE
		var wl := float(b["water_level"])
		if wl > -900.0:
			wl *= SphereTerrain.FEATURE_SCALE
		# (one planet at a time, with a pause between them: setting up a planet's terrain is a
		# big job and made a stutter)
		if Time.get_ticks_msec() < _next_bake_ms:
			_bake_queue.push_front(n)
			return
		_next_bake_ms = Time.get_ticks_msec() + 15000
		var tt := Time.get_ticks_usec()
		SphereTerrain.skip_rivers = true
		var t := SphereTerrain.new(pid, b["terrain"], rad, wl, SolarSystem.LANDING.normalized())
		SphereTerrain.skip_rivers = false
		Prof.note("sky planet %s set up in %.0f ms" % [pid, (Time.get_ticks_usec() - tt) / 1000.0])
		_baking = {"n": n, "terrain": t, "img": Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8), "row": 0, "water": str(b["water"]), "wl": wl}
		return
	var t2: SphereTerrain = _baking["terrain"]
	var img: Image = _baking["img"]
	var kind: String = _baking["water"]
	var wl2 := float(_baking["wl"])
	var amp := float(t2.conf.get("amp", 8.0))
	# (a small slice of rows per frame, by time: two rows took 4 ms in every frame)
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 700:
		var y := int(_baking["row"])
		if y >= TEX_H:
			break
		var lat := (0.5 - (y + 0.5) / TEX_H) * PI
		# (pixel by pixel, so the slice really stays small)
		var x := int(_baking.get("col", 0))
		if true:
			var lon := ((x + 0.5) / TEX_W - 0.5) * TAU
			var d := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var h := t2.height(d)
			var c := t2.vertex_color(d, h, 0.0).linear_to_srgb()
			var glow := 0.0
			if wl2 > -900.0 and h < wl2:
				match kind:
					"ocean":
						c = Color("#1f8f98").lerp(Color("#0a2f5c"), clampf((wl2 - h) / 8.0, 0.0, 1.0))
					"lava":
						c = Color(1.0, 0.45, 0.1)
						glow = 1.0
					"ice":
						c = Color("#9fd4f5")
			else:
				c = c * (0.85 + 0.3 * clampf(h / maxf(amp * 2.0, 1.0), -0.5, 1.0))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, glow))
		x += 1
		if x >= TEX_W:
			x = 0
			_baking["row"] = y + 1
		_baking["col"] = x
	if int(_baking["row"]) >= TEX_H:
		var n2 := int(_baking["n"])
		TEX[n2] = ImageTexture.create_from_image(img)
		_baking = {}
		if bodies.has(n2):
			var m := (bodies[n2] as MeshInstance3D).material_override as ShaderMaterial
			m.set_shader_parameter("tex", TEX[n2])
			m.set_shader_parameter("has_tex", 1.0)


const BODY_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D tex : source_color, filter_linear, repeat_enable;
uniform float has_tex = 0.0;
uniform vec4 base_col : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec4 atmo : source_color = vec4(0.6, 0.7, 1.0, 0.8);
uniform vec4 cloud : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float seed = 0.0;
varying vec3 ln;
varying vec3 wn;
float hash(vec3 p) { uvec3 q = uvec3(ivec3(round(p))); uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u) ^ (q.z * 2798796415u); h = (h ^ (h >> 16u)) * 2246822519u; h = h ^ (h >> 13u); return float(h & 16777215u) / 16777215.0; }
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	ln = normalize(VERTEX);
	wn = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
void fragment() {
	vec2 uv = vec2(atan(ln.z, ln.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(ln.y, -1.0, 1.0)) / 3.14159265);
	vec4 t = has_tex > 0.5 ? texture(tex, uv) : vec4(base_col.rgb * (0.8 + 0.4 * vnoise(ln * 6.0 + seed)), 0.0);
	float l = dot(wn, normalize(sun_dir));
	float lit = smoothstep(-0.12, 0.2, l);
	vec3 col = t.rgb * (0.03 + 0.97 * clamp(l * 1.1, 0.0, 1.0));
	// clouds drifting slowly
	float cl = smoothstep(0.55, 0.75, vnoise(ln * 5.0 + vec3(TIME * 0.01, 0.0, seed)) * 0.65 + vnoise(ln * 13.0 + seed) * 0.35);
	col = mix(col, cloud.rgb * (0.04 + 0.96 * lit), cl * cloud.a);
	// lava glows also at night
	col += vec3(1.0, 0.45, 0.12) * t.a * (0.6 + 0.4 * (1.0 - lit));
	// air glow on the rim of the day side
	vec3 vn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float rim = pow(1.0 - clamp(dot(vn, VIEW), 0.0, 1.0), 3.0);
	col += atmo.rgb * rim * atmo.a * (0.08 + 0.92 * lit);
	ALBEDO = col;
}
"""

const SKY_SHADER := """
shader_type sky;
uniform sampler2D stars : source_color, filter_linear, repeat_enable;
uniform mat3 rot = mat3(1.0);
uniform float star_k = 1.0;
uniform vec3 air = vec3(0.0);
// (Dec 26) the soft picture of the sky that lights everything and is mirrored in glass, metal and wet stone
// (32 x 32, the engine draws it anew all the time): from the same colours as the shell of air (Looks.SKY)
uniform vec3 sk_up = vec3(0.0, 1.0, 0.0);
uniform vec3 sk_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sk_top = vec3(0.3);
uniform vec3 sk_hor = vec3(0.6);
uniform vec3 sk_dusk = vec3(1.0, 0.45, 0.16);
uniform vec3 sk_ground = vec3(0.1);
uniform vec3 sk_lamp = vec3(1.0);       // colour and strength of the sun
uniform float sk_gloom = 0.0;
void sky() {
	if (AT_CUBEMAP_PASS) {
		vec3 e = normalize(EYEDIR);
		float mu = dot(e, sk_up);
		float sm = dot(sk_up, sk_sun);
		float dy = smoothstep(-0.20, 0.16, sm);
		float hz = exp(-max(mu, 0.0) * 3.6);
		vec3 k = mix(sk_top * 0.95, sk_hor * 1.25, hz * 0.94);
		float dusk = smoothstep(0.38, 0.02, sm) * smoothstep(-0.30, -0.02, sm);
		float sd = max(dot(e, sk_sun), 0.0);
		k = mix(k, sk_dusk * (0.35 + 0.8 * sd), dusk * hz * 0.7);
		k += sk_lamp * (pow(sd, 4.0) * 0.22 + pow(sd, 24.0) * 0.9) * (0.2 + 0.8 * dy);
		k = mix(k, vec3(dot(k, vec3(0.3, 0.55, 0.15))) * 0.55, sk_gloom * 0.85);
		k = mix(vec3(0.016, 0.024, 0.055) + sk_top * 0.05, k, dy);
		k = mix(sk_ground, k, smoothstep(-0.16, 0.05, mu));
		COLOR = k;
	} else {
	vec3 d = normalize(rot * EYEDIR);
	vec2 uv = vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.14159265);
	vec3 c = textureLod(stars, uv, 0.0).rgb;
	// the bright stars twinkle
	float b = max(c.r, max(c.g, c.b));
	float ph = sin(uv.x * 2900.0) * 3.0 + sin(uv.y * 2300.0) * 3.0;
	COLOR = c * (1.0 + smoothstep(0.5, 0.85, b) * 0.4 * sin(TIME * 2.6 + ph)) * 1.35 * star_k + air * (1.0 - star_k);
	}
}
"""
