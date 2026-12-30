class_name Rivers
extends Node3D
## Draws the rivers, streams, pools and lakes that SphereTerrain traced and carved.
##
## (Dec 26: rebuilt.) They used to be ribbons and discs lying across each other: where two met, or a
## river turned back, you saw layers of tape. Now there is ONE skin of water: a fine net over all the
## places near water, whose height is the water level there (SphereTerrain._water_q - the same answer the
## ground, the current and your boots get). It reaches a little way under the banks, so the shore is simply
## where the ground comes out of the water. And it is drawn with the water of the sea (WaterSurface: the
## same ripples, wavelets, sparkles, foam and mirrored sky), only carried along by the current - and on
## Verdis lighter and greener, with the forest mirrored in it.

const CELL := 0.75               # m between the knots of the net
const CHUNK := 28                # pieces of so many cells (what you do not see is not drawn)
const BODY := 4096               # (keys: knot * BODY + body of water)

var world: SphereWorld
var mat: ShaderMaterial
var falls: Array = []            # [position, up, strength] of waterfalls (mist, sound)
var sheets: Array = []           # the finished meshes (kept in art/planets, see Baked)
var ripples := PackedVector4Array()
var ripple_p := PackedVector4Array()
var rings_n := 0
var ripple_next := 0
const RIPPLES := 24


func setup(w: SphereWorld) -> void:
	world = w
	var t := w.terrain
	if t.rivers.is_empty() and t.lakes.is_empty():
		return
	var lava := t.river_liquid == "lava"
	mat = ShaderMaterial.new()
	if lava:
		mat.shader = ShaderStore.of(LAVA_RIVER)
	else:
		mat.shader = ShaderStore.of(fresh_code())
		var look := w.water_look()
		mat.set_shader_parameter("shallow", look[0])
		mat.set_shader_parameter("deep", look[1])
		mat.set_shader_parameter("sky_col", w.biome["sky_top"])
		mat.set_shader_parameter("horizon_col", w.biome["sky_horizon"])
		mat.set_shader_parameter("forest", {"verdis": 1.0, "aquora": 0.35, "mycelia": 0.3}.get(w.pid, 0.0))
		for i in RIPPLES:
			ripples.append(Vector4(0, 0, 0, -100.0))
			ripple_p.append(Vector4.ZERO)
		mat.set_shader_parameter("rip", Looks.ripple3())
		mat.set_shader_parameter("lat", Looks.tex("lattice"))
	var kept: Array = Baked.of(w.pid, t).get("water", [])
	if kept.is_empty():
		await _net()
	else:
		sheets = kept
	for m: ArrayMesh in sheets:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	await w._breathe()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(w.pid) + 4242
	for rv: Dictionary in t.rivers:
		_mist(rv, lava)
		if not lava:
			_bed_rocks(rv, rng)
			await w._breathe()


## The rain, the light and the time (every frame, by SphereWorld)
func light(day: float, sun_dir: Vector3, wave: float, rain: float) -> void:
	if mat == null or world.terrain.river_liquid == "lava":
		return
	mat.set_shader_parameter("now", world.t)
	mat.set_shader_parameter("day", day)
	mat.set_shader_parameter("sun_dir", sun_dir)
	mat.set_shader_parameter("wave", wave)
	mat.set_shader_parameter("rain", rain)
	if rings_n == 0:
		return
	# (only the rings that are still under way)
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	for i in ripples.size():
		if ripple_p[i].x > 0.0 and world.t - ripples[i].w < 7.0:
			a.append(ripples[i])
			b.append(ripple_p[i])
	if a.size() > 0:
		mat.set_shader_parameter("ripples", a)
		mat.set_shader_parameter("ripple_p", b)
	if a.size() != rings_n:
		rings_n = a.size()
		mat.set_shader_parameter("ripple_n", rings_n)


## A ring wave at p (like WaterSurface.add_ripple)
func add_ripple(p: Vector3, strength: float, size := 1.0) -> void:
	if ripples.is_empty() or not world.terrain._water_q(p.normalized() * world.radius) or world.terrain.q1.e > 0.3:
		return
	var s := p.normalized() * (world.radius + world.terrain.q_lvl)
	ripples[ripple_next] = Vector4(s.x, s.y, s.z, world.t)
	ripple_p[ripple_next] = Vector4(strength, maxf(size, 0.12), 0, 0)
	ripple_next = (ripple_next + 1) % RIPPLES
	rings_n = -1


# ================================================================== the net
## A cube around the planet, its grid pulled onto the sphere with even steps
static func _face_dir(f: int, a: float, b: float) -> Vector3:
	var x := tan((a - 0.5) * PI * 0.5)
	var y := tan((b - 0.5) * PI * 0.5)
	match f:
		0: return Vector3(1, y, -x).normalized()
		1: return Vector3(-1, y, x).normalized()
		2: return Vector3(x, 1, -y).normalized()
		3: return Vector3(x, -1, y).normalized()
		4: return Vector3(x, y, 1).normalized()
	return Vector3(-x, y, -1).normalized()


## Which cell of the grid (n cells along an edge) a direction lies in: [face, i, j] as one number
static func _cell_of(d: Vector3, n: int) -> int:
	var ad := d.abs()
	var f := 0
	var x := 0.0
	var y := 0.0
	if ad.x >= ad.y and ad.x >= ad.z:
		f = 0 if d.x > 0.0 else 1
		x = -d.z / ad.x if f == 0 else d.z / ad.x
		y = d.y / ad.x
	elif ad.y >= ad.z:
		f = 2 if d.y > 0.0 else 3
		x = d.x / ad.y
		y = -d.z / ad.y if f == 2 else d.z / ad.y
	else:
		f = 4 if d.z > 0.0 else 5
		x = d.x / ad.z if f == 4 else -d.x / ad.z
		y = d.y / ad.z
	var i := clampi(int((atan(x) / (PI * 0.5) + 0.5) * n), 0, n - 1)
	var j := clampi(int((atan(y) / (PI * 0.5) + 0.5) * n), 0, n - 1)
	return (f * n + i) * n + j


class Piece:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var g := PackedFloat32Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	var known := {}


func _net() -> void:
	var t := world.terrain
	var n := ceili(t.radius * PI * 0.5 / CELL)
	var cells := {}
	# ---- which cells are near water
	for rv: Dictionary in t.rivers:
		var pts: Array = rv["pts"]
		var ws: Array = rv["w"]
		for i in pts.size() - 1:
			var a: Vector3 = pts[i] * t.radius
			var b: Vector3 = pts[i + 1] * t.radius
			var side := (pts[i] as Vector3).cross(b - a).normalized()
			var half := float(ws[i + 1]) + 1.1
			for q in 5:
				var c := a.lerp(b, q / 5.0)
				var x := -half
				while x <= half:
					cells[_cell_of(c + side * x, n)] = true
					x += CELL * 0.55
		if bool(rv["pool"]):
			_disc_cells(cells, pts[pts.size() - 1], float(rv["pool_r"]) + 1.1, n)
		await world._breathe()
	for lk: Dictionary in t.lakes:
		_disc_cells(cells, lk["c"], float(lk["r"]) * 1.1 + 1.1, n)
		await world._breathe()
	# ---- the cells, sorted into pieces; every cell belongs to one body of water (its own current)
	var parts := {}
	var count := 0
	for key: int in cells:
		var j := key % n
		var i := (key / n) % n
		var f := key / (n * n)
		var mid := _face_dir(f, (i + 0.5) / n, (j + 0.5) / n) * t.radius
		count += 1
		if count % 400 == 0:
			await world._breathe()
		if not t._water_q(mid) or t.q1.e > 1.3:
			continue
		var id := t.q1.id
		var pk := (f * 1000 + i / CHUNK) * 1000 + j / CHUNK
		if not parts.has(pk):
			parts[pk] = Piece.new()
		var pt: Piece = parts[pk]
		var ix := PackedInt32Array()
		for q in 4:
			var vi := i + (1 if q == 1 or q == 2 else 0)
			var vj := j + (1 if q >= 2 else 0)
			var vk := (vi * (n + 1) + vj) * BODY + id
			if not pt.known.has(vk):
				pt.known[vk] = pt.v.size()
				_knot(pt, _face_dir(f, vi / float(n), vj / float(n)), id)
			ix.append(int(pt.known[vk]))
		pt.i.append_array(PackedInt32Array([ix[0], ix[1], ix[2], ix[0], ix[2], ix[3]]))
	for pk: int in parts:
		var pt: Piece = parts[pk]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pt.v
		arr[Mesh.ARRAY_NORMAL] = pt.n
		arr[Mesh.ARRAY_TANGENT] = pt.g
		arr[Mesh.ARRAY_TEX_UV] = pt.u
		arr[Mesh.ARRAY_COLOR] = pt.c
		arr[Mesh.ARRAY_INDEX] = pt.i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		sheets.append(m)


func _disc_cells(cells: Dictionary, c: Vector3, r: float, n: int) -> void:
	var b := SphereTerrain.surface_basis(c, 0.0)
	var s := CELL * 0.55
	var k := ceili(r / s)
	for x in range(-k, k + 1):
		for y in range(-k, k + 1):
			if (x * x + y * y) * s * s <= r * r:
				cells[_cell_of(c * world.radius + b.x * x * s + b.z * y * s, n)] = true


## One knot of the net: where the water stands there and how it runs
func _knot(pt: Piece, d: Vector3, id: int) -> void:
	var t := world.terrain
	t._water_q(d * t.radius)
	var q := t.q1 if t.q1.id == id or t.q2.id != id else t.q2
	var deep := maxf(t._bed(t.q1), t._bed(t.q2))
	if t.q1.e >= 0.0:
		deep = -t.q1.e * 0.12
	var end_k := 1.0
	if world.water_level > -900.0:
		end_k = clampf((t.q_lvl - world.water_level + 0.40) / 0.6, 0.0, 1.0)     # (it fades into the sea)
	pt.v.append(d * (t.radius + t.q_lvl))
	pt.n.append(d)
	var tg := q.tang - d * q.tang.dot(d)
	tg = tg.normalized() if tg.length() > 0.01 else SphereTerrain.surface_basis(d, 0.0).x
	pt.g.append_array(PackedFloat32Array([tg.x, tg.y, tg.z, 1.0]))
	pt.u.append(Vector2(q.side, q.along))
	var speed := 0.0
	if id < SphereTerrain.LAKE_ID:
		speed = 0.5 if bool((t.rivers[id] as Dictionary).get("stream", false)) else 0.8
	pt.c.append(Color(clampf(q.drop * 2.2, 0.0, 1.0), end_k * (1.0 - 0.5 * t.rain_k(d)), clampf((deep + 1.0) / 5.0, 0.0, 1.0), speed))


## Mist over the waterfalls
func _mist(rv: Dictionary, lava: bool) -> void:
	var pts: Array = rv["pts"]
	var surfs: Array = rv["surf"]
	for i in range(1, pts.size()):
		var drop := (float(surfs[i - 1]) - float(surfs[i])) / 2.0
		if drop < 0.35:
			continue
		var d: Vector3 = pts[i]
		var p := CPUParticles3D.new()
		p.amount = 24
		p.lifetime = 2.5
		p.local_coords = false
		p.direction = Vector3.UP
		p.spread = 50.0
		p.initial_velocity_min = 0.2
		p.initial_velocity_max = 0.6
		p.gravity = Vector3.ZERO
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		p.mesh = Particles.soft_quad(0.6)
		p.material_override = Particles.material(Color.WHITE, lava)
		var g := Gradient.new()
		var mc := Color(1.0, 0.5, 0.15, 0.5) if lava else Color(0.95, 0.98, 1.0, 0.30)
		g.set_color(0, mc)
		g.set_color(1, Color(mc, 0.0))
		p.color_ramp = g
		p.visibility_range_end = 70.0
		add_child(p)
		p.position = d * (world.radius + float(surfs[i]))
		p.basis = SphereTerrain.surface_basis(d, 0.0)


## Stones in the beds of streams and rivers: rounded, wet, some sticking out of the water with
## white water swirling around them (like a mountain stream)
func _bed_rocks(rv: Dictionary, rng: RandomNumberGenerator) -> void:
	var t := world.terrain
	var pts: Array = rv["pts"]
	var ws: Array = rv["w"]
	var holder := Node3D.new()
	add_child(holder)
	var stream := bool(rv.get("stream", false))
	var i := 2
	while i < pts.size() - 2:
		i += rng.randi_range(2, 5) if stream else rng.randi_range(4, 9)
		if i >= pts.size() - 1:
			break
		var d: Vector3 = pts[i]
		var nxt: Vector3 = pts[i + 1]
		var tang := nxt - d
		tang = (tang - d * tang.dot(d)).normalized()
		var side := d.cross(tang)
		var w := float(ws[i])
		var off := rng.randf_range(-0.8, 0.8) * w
		var dd := (d * t.radius + side * off).normalized()
		var sz := rng.randf_range(0.18, 0.45) * (1.0 if stream else 1.4)
		var col := Color("#6a6a64").lerp(Color("#8a8478"), rng.randf())
		var rock := WorldProps.rock(rng, col, sz, 0.55)
		holder.add_child(rock)
		var bed := t.height(dd)
		rock.position = dd * (t.radius + bed + sz * 0.25)
		rock.basis = SphereTerrain.surface_basis(dd, rng.randf() * TAU)
		world.obstacles.append([rock.position, sz * 0.7, 1])
	CMesh.merge_deep(holder)
	for c2 in holder.get_children():
		var gi := c2 as GeometryInstance3D
		if gi:
			gi.visibility_range_end = 90.0


# ================================================================== the water of the sea, on a current
## Built from the functions of the sea shader itself (WaterSurface.WATER_BODY), so both always stay the
## same water; what is written here is only how they are put together for shallow, running water.
static var _fresh := ""

static func fresh_code() -> String:
	if _fresh != "":
		return _fresh
	var src: String = WaterSurface.WATER_BODY
	var fun := ""
	for e: Array in [["float hash2(", "// the shape across a tsunami"], ["float rings(vec3 p", "// small wind wavelets of wavelength"],
			["vec4 small_sea(", "// The small CHOP that"], ["float sharp_chop(", "// Steep, irregular ripples of"], ["vec3 steep_ripples(", "// the sun's glitter:"], ["float glitter_cells(", "void vertex() {"]]:
		var a := src.find(e[0])
		fun += src.substr(a, src.find(e[1], a) - a) + "\n"
	fun = fun.replace("normalize(ax1 - up * dot(ax1, up))", "normalize(v_run - up * dot(v_run, up))")
	_fresh = FRESH_HEAD + fun + FRESH_MAIN
	return _fresh


const FRESH_HEAD := "shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, world_vertex_coords, shadows_disabled, unshaded;
uniform vec4 deep : source_color = vec4(0.03, 0.19, 0.31, 1.0);
uniform vec4 shallow : source_color = vec4(0.21, 0.79, 0.78, 1.0);
uniform vec4 sky_col : source_color = vec4(0.4, 0.6, 0.9, 1.0);
uniform vec4 horizon_col : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform float wave = 0.3;
uniform float rain = 0.0;
uniform float day = 1.0;
uniform float now = 0.0;
uniform float forest = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform sampler3D rip : filter_linear, repeat_enable;
uniform sampler2D lat : filter_linear, repeat_enable;
uniform int ripple_n = 0;
uniform vec4 ripples[24];
uniform vec4 ripple_p[24];
varying vec3 wp;
varying vec3 v_run;
varying vec2 v_uv;
varying vec4 v_c;
// (the map of running water: metres along and across, already in the point that is handed over)
vec2 flat2(vec3 p) {
	vec3 u = normalize(wp);
	vec3 a = normalize(v_run - u * dot(v_run, u));
	return vec2(dot(p, a), dot(p, cross(u, a)));
}
"
const FRESH_MAIN := "void vertex() {
	wp = VERTEX;
	v_run = TANGENT;
	v_uv = UV;
	v_c = COLOR;
}
void fragment() {
	vec3 up = normalize(wp);
	float steep = v_c.r;
	float depth = v_c.b * 5.0 - 1.0;
	float speed = v_c.a;
	float shade = clamp(2.0 - v_c.g * 2.0, 0.0, 1.0);
	float ends = smoothstep(0.0, 0.45, v_c.g);
	float cam_d = length(VERTEX);
	vec3 wdir = normalize(v_run - up * dot(v_run, up));
	vec3 sdir = cross(up, wdir);
	// the same ripples as on the sea; the current carries them along (metres along, metres across)
	vec2 q = vec2(v_uv.y - speed * now, v_uv.x);
	vec3 p = wdir * q.x + sdir * q.y;
	float pix = length(fwidth(wp)) * 0.4;
	float run = clamp(speed * 0.5 + steep * 1.5, 0.0, 1.0);
	float shoal = clamp(depth / 0.5, 0.0, 1.0);
	vec3 g = vec3(0.0);
	vec3 cgr;
	float chop_amp = (0.55 + wave * 0.5 + steep * 1.8) * mix(0.25, 1.0, shoal);
	float chop_h = sharp_chop(p, up, chop_amp, max(pix * 6.0, 0.05), cgr);
	g += cgr * 0.5;
	float chop_c = clamp(chop_h / max(0.012 * chop_amp, 0.003), -1.0, 1.0);
	float rf = 0.0;
	if (cam_d < 26.0) {
		vec3 gr = vec3(0.0);
		rings(wp, gr, rf);
		g += gr;
	}
	float f_fine = 1.0 - smoothstep(0.003, 0.009, pix);
	float f_small = 1.0 - smoothstep(0.009, 0.028, pix);
	float wind_k = 0.8 + wave * 0.8 + run * 0.5;
	float gust = vnoise(q * 0.21 + vec2(now * 0.07, 0.0));
	vec3 tiny = vec3(0.0);
	vec3 glit = vec3(0.0);
	float micro_c = 0.0;
	float rough = 0.0;
	if (f_fine > 0.01) {
		float e1; float c1;
		vec3 fine = steep_ripples(p, wdir, sdir, 0.06, 0.0, e1, c1);
		float kf = f_fine * (0.42 + 0.12 * wind_k + rain * 0.5);
		tiny += fine * kf; glit += fine * f_fine * (0.45 + rain * 0.2); rough += e1 * kf; micro_c += c1 * f_fine;
	}
	if (f_small > 0.01) {
		float e2; float c2;
		vec3 small = steep_ripples(p, wdir, sdir, 0.16, 3.7, e2, c2);
		float ks = f_small * (0.48 + 0.16 * wind_k + steep * 0.4);
		tiny += small * ks; glit += small * f_small * 0.45; rough += e2 * ks * 0.6; micro_c += c2 * f_small;
	}
	tiny *= 0.75 + 0.6 * gust;
	float wl_lod = log2(max(cam_d, 5.0) / 5.0);
	float wl_lo = floor(wl_lod);
	float wl_k = wl_lod - wl_lo;
	float wl_lam = 0.22 * exp2(wl_lo);
	vec3 wl = wavelets(p, wdir, sdir, wl_lam) * (1.0 - wl_k * 0.35) + wavelets(p, wdir, sdir, wl_lam * 2.0) * wl_k;
	tiny += wl * (0.26 + 0.12 * wind_k) * (0.85 + 0.3 * gust);
	rough = clamp(rough * 0.9 + rain * 0.35, 0.0, 1.0);
	// rain drops: small expanding rings
	vec2 rc = v_uv * 5.0;
	vec2 cell = floor(rc);
	float phase = fract(now * 1.3 + hash2(cell));
	float rnd = hash2(cell + 57.0);
	float rdist = length(fract(rc) - vec2(0.3) - 0.4 * vec2(rnd, fract(rnd * 7.13)));
	float drop = rain * step(1.0 - clamp(rain * 0.45, 0.0, 0.45), rnd) * (1.0 - smoothstep(0.0, 0.05, abs(rdist - phase * 0.3))) * (1.0 - phase) * (1.0 - smoothstep(18.0, 60.0, cam_d));
	vec3 slope = g - up * dot(g, up);
	vec3 n = normalize(up - slope * 0.5 + tiny + (wdir + sdir) * drop * 0.35);
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 nr = normalize((VIEW_MATRIX * vec4(normalize(up - slope * 0.15 + glit * 0.12 + wl * 0.05 + (wdir + sdir) * drop * 0.3), 0.0)).xyz);
	// ---- colour: light green over the gravel, deep forest green where you can not see the bottom
	float dd = max(depth, 0.0);
	float shallow_k = exp(-dd * 1.15);
	vec3 water = mix(deep.rgb, shallow.rgb, clamp(shallow_k * 0.85 + 0.10, 0.0, 1.0));
	water *= 1.0 - clamp(-chop_c, 0.0, 1.0) * 0.06;
	water = mix(water, shallow.rgb, clamp(chop_c, 0.0, 1.0) * 0.07);
	water *= 0.985 + 0.03 * clamp(0.5 + 0.35 * chop_c + micro_c * 1.6, 0.0, 1.0);
	vec3 sun_t = normalize(sun_dir - up * dot(sun_dir, up) + up * 0.0001);
	water *= 1.0 + clamp(dot(glit + tiny, sun_t), -0.7, 0.7) * 0.05;
	// ---- foam: torn white water in the rapids, a thin lace along the shore, rings round your legs
	float rapid = smoothstep(0.22, 1.0, steep);
	float foam = lacy(vec2(q.x * 0.7, q.y * 1.7), rapid * (0.45 + 0.55 * vnoise(q * vec2(0.5, 1.1)))) * smoothstep(0.02, 0.15, dd) * 0.9;
	float lace = vnoise(q * vec2(2.1, 4.0) + vec2(now * 0.10, 0.0)) * 0.6 + vnoise(q * vec2(6.0, 9.0) - vec2(now * 0.2, 0.0)) * 0.4;
	foam += (1.0 - smoothstep(0.01, 0.10, depth)) * smoothstep(0.50, 0.68, lace) * (0.25 + 0.5 * run) * (1.0 - smoothstep(20.0, 45.0, cam_d));
	foam += rf * 0.6 + drop * 0.45;
	foam = clamp(foam, 0.0, 1.0);
	water = mix(water, vec3(0.86, 0.89, 0.85), foam);
	// ---- what it mirrors: the sky with its clouds, and where the forest stands, its dark green wall
	vec3 rv = reflect(-VIEW, nr);
	vec3 rw = (INV_VIEW_MATRIX * vec4(rv, 0.0)).xyz;
	float rup = dot(rw, up);
	vec3 refl = mix(horizon_col.rgb, sky_col.rgb, smoothstep(-0.05, 0.75, rup)) * mix(1.0, 0.78, smoothstep(0.55, 1.0, rup));
	vec2 cq = vec2(dot(rw, wdir), dot(rw, sdir)) / max(rup + 0.15, 0.08);
	float cl = smoothstep(0.45, 0.8, vnoise(cq * 1.6 + vec2(now * 0.02, 0.0)) * 0.65 + vnoise(cq * 4.1 - vec2(0.0, now * 0.03)) * 0.35) * (1.0 - rain * 0.5) * smoothstep(-0.05, 0.25, rup);
	refl = mix(refl, mix(horizon_col.rgb, vec3(1.0), 0.6), cl * 0.3);
	vec2 az = normalize(vec2(rw.x + rw.y * 0.31, rw.z - rw.y * 0.17) + 1e-5);
	float crown = 0.20 + 0.26 * vnoise(az * 5.0 + 3.0) + 0.10 * vnoise(az * 19.0) + shade * 0.45;
	vec3 leaf = mix(vec3(0.055, 0.105, 0.035), vec3(0.20, 0.30, 0.09), vnoise(az * 26.0 + vec2(0.0, rup * 22.0)));
	refl = mix(refl, leaf, forest * smoothstep(crown + 0.05, crown - 0.05, rup) * 0.85);
	float fr = 0.03 + 0.97 * pow(1.0 - clamp(dot(normalize((VIEW_MATRIX * vec4(normalize(up - slope * 0.1), 0.0)).xyz), VIEW), 0.0, 1.0), 5.0);
	// ---- the sun sparkles on the ripples
	vec3 n0 = normalize(up - slope * 0.1 + wl * 0.06);
	vec3 Vw = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 Lw = normalize(sun_dir);
	float g_sig = 0.016 + 0.006 * wind_k + rain * 0.015;
	float g_lod = log2(max(pix * 4.0, 0.035) / 0.035);
	float g_lo = floor(g_lod);
	float g_k = g_lod - g_lo;
	float g_cs = 0.035 * exp2(g_lo);
	float glint = glitter_cells(q, g_cs, n0, wdir, sdir, Vw, Lw, g_sig, 0.03) * (1.0 - g_k) + glitter_cells(q + vec2(17.3, 5.1), g_cs * 2.0, n0, wdir, sdir, Vw, Lw, g_sig, 0.03) * g_k;
	glint = min(glint * 0.55, 0.42) + 0.06 * exp(-(1.0 - dot(reflect(-Vw, n0), Lw)) / (4.0 * g_sig * g_sig));
	vec3 col = water * mix(0.22, 1.0, day);
	float lit = dot(normalize(up - slope * 0.5), Lw);
	col *= mix(0.9, 1.06, clamp(lit * 0.5 + 0.5, 0.0, 1.0)) * (1.0 - foam) + foam;
	col = mix(col, mix(refl, water, 0.12) * mix(0.15, 1.0, day), min(fr, 0.8) * (1.0 - foam));
	col *= 1.0 - shade * 0.35;
	col += vec3(1.0, 0.97, 0.9) * glint * day * (1.0 - foam) * (1.0 - shade * 0.7);
	bool above = dot(CAMERA_POSITION_WORLD - wp, up) > 0.0;
	NORMAL = above ? nv : -nv;
	if (above) {
		ALBEDO = col;
		float graze = 1.0 - clamp(dot(nv, VIEW), 0.0, 1.0);
		ALPHA = clamp(mix(0.26, 0.95, smoothstep(0.03, 1.5, dd)) + graze * graze * 0.45 + foam * 0.7, 0.0, 1.0) * smoothstep(-0.02, 0.05, depth) * ends;
	} else {
		float straight = clamp(dot(-nv, VIEW), 0.0, 1.0);
		float window = smoothstep(0.55, 0.85, straight);
		float caust = 0.5 + 0.5 * sin(q.x * 2.3 + now * 1.6 + sin(q.y * 1.7 + now)) * sin(q.y * 2.1 - now * 1.3);
		ALBEDO = mix(deep.rgb * 0.35, mix(shallow.rgb, sky_col.rgb, 0.5) * (0.6 + 0.4 * caust), window) * (0.15 + 0.85 * day) * (0.5 + window);
		ALPHA = 0.6;
	}
}
"

## Lava on the same net: a dark crust that drifts and breaks open over the bright melt
const LAVA_RIVER := "shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
varying vec4 v_c;
varying vec2 v_uv;
void vertex() { v_c = COLOR; v_uv = UV; }
float hash(vec2 p) { uvec2 q = uvec2(ivec2(round(p))); uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u); h = (h ^ (h >> 16u)) * 2246822519u; h = h ^ (h >> 13u); return float(h & 16777215u) / 16777215.0; }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float steep = v_c.r;
	float depth = v_c.b * 5.0 - 1.0;
	vec2 q = vec2(v_uv.x, v_uv.y - TIME * v_c.a * 0.55);
	q += (vec2(vnoise(q * 0.7), vnoise(q * 0.7 + 9.0)) - 0.5) * 1.2;
	float a = vnoise(q * 1.1);
	float b = vnoise(q * 2.7 + 4.0);
	float c = vnoise(q * 7.0);
	float crack = smoothstep(0.10, 0.0, abs(a * 0.6 + b * 0.4 - 0.5 + (c - 0.5) * 0.08));
	float bank = smoothstep(0.32, 0.02, depth);
	float crust = clamp(smoothstep(0.42, 0.62, a * 0.65 + b * 0.35) + bank * 0.8 - steep * 0.6, 0.0, 1.0) * (1.0 - crack * (1.0 - bank * 0.6));
	vec3 hot = mix(vec3(1.0, 0.36, 0.05), vec3(1.0, 0.74, 0.26), b * (1.0 - bank));
	ALBEDO = mix(hot * 0.3, vec3(0.075, 0.042, 0.032) * (0.6 + c), crust);
	EMISSION = hot * (1.0 - crust) * (2.0 + steep * 1.5) + vec3(0.9, 0.18, 0.02) * crust * 0.10;
	ROUGHNESS = mix(0.4, 0.95, crust);
	ALPHA = smoothstep(-0.05, 0.02, depth);
}
"
