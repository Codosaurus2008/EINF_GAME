class_name Looks
extends RefCounted
## (Dec 23) The realistic look of the planets: photo-based ground (ambientCG scans, CC0),
## leaves / fronds / bark rendered into textures (art/nature), and the shaders for the ground,
## grass, flowers, leaves, fungi, sky and clouds. Every planet keeps its own colours: the ground
## textures only carry detail (light / dark, structure), the colour comes from the planet.

const DIR := "res://art/nature/"
static var _tex := {}
static var _noise3: ImageTexture3D = null


## A texture of art/nature. Works also before the Godot editor has imported the picture (then it
## is read straight from the file).
static func tex(id: String) -> Texture2D:
	if _tex.has(id):
		return _tex[id]
	var path := DIR + id + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	if t == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	_tex[id] = t
	return t


## Soft 3D noise (64 x 64 x 64, repeats): r = billowy clouds, g = fine cells, b = smooth noise
static func noise3() -> ImageTexture3D:
	if _noise3 == null:
		var t := tex("noise3")
		var img := t.get_image() if t != null else null
		var slices: Array[Image] = []
		if img == null:
			img = Image.create(512, 512, false, Image.FORMAT_RGB8)
			img.fill(Color(0.5, 0.5, 0.5))
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		_noise_b = img.get_data()
		for z in 64:
			slices.append(img.get_region(Rect2i((z % 8) * 64, (z / 8) * 64, 64, 64)))
		_noise3 = ImageTexture3D.new()
		_noise3.create(Image.FORMAT_RGBA8, 64, 64, 64, false, slices)
	return _noise3


static var _ripple3: ImageTexture3D = null


## (Dec 26) A short film of small waves, seen from above, that repeats in every direction and in time: 60 wave
## trains round the wind (+x), their crests drawn together as in real water. 16 waves wide, 4 swings long.
## r, g = slope along and across the wind, b = height. (Made by a script of mine, not a photograph.)
static func ripple3() -> ImageTexture3D:
	if _ripple3 == null:
		var t := tex("ripple3")
		var img := t.get_image() if t != null else null
		if img == null:
			img = Image.create(2048, 1024, false, Image.FORMAT_RGB8)
			img.fill(Color(0.5, 0.5, 0.5))
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		var slices: Array[Image] = []
		for z in 32:
			slices.append(img.get_region(Rect2i((z % 8) * 256, (z / 8) * 256, 256, 256)))
		_ripple3 = ImageTexture3D.new()
		_ripple3.create(Image.FORMAT_RGBA8, 256, 256, 32, false, slices)
	return _ripple3


static var _noise_b := PackedByteArray()


## The same noise for the rules of the game (what floats on a wave has to know its shape): 0..1, like
## textureLod(noise3, p, 0.0) in a shader; ch = 0 red, 1 green, 2 blue
static func noise_at(p: Vector3, ch := 0) -> float:
	if _noise_b.is_empty():
		noise3()
	var q := p * 64.0 - Vector3.ONE * 0.5
	var f := q.floor()
	var k := q - f
	var s := 0.0
	for i in 8:
		var x := posmod(int(f.x) + (i & 1), 64)
		var y := posmod(int(f.y) + ((i >> 1) & 1), 64)
		var z := posmod(int(f.z) + (i >> 2), 64)
		s += _noise_b[(((z >> 3) * 64 + y) * 512 + (z & 7) * 64 + x) * 4 + ch] / 255.0 * (k.x if i & 1 else 1.0 - k.x) * (k.y if i & 2 else 1.0 - k.y) * (k.z if i & 4 else 1.0 - k.z)
	return s


## Which ground each planet has: [soil, plant cover, loose stones, cliffs, metres per picture]
const GROUND := {
	"pebble": ["sand", "soil", "rubble", "cliff", 3.4],
	"glacia": ["snow", "snow", "rubble", "cliff", 4.6],
	"mycelia": ["soil", "soil", "rubble", "cliff", 3.2],
	"aquora": ["sand", "soil", "rubble", "cliff", 3.0],
	"verdis": ["soil", "soil", "rubble", "cliff", 3.2],
	"ferrum": ["sand", "rubble", "rubble", "cliff", 3.2],
	"voltara": ["sand", "soil", "rubble", "cliff", 3.4],
	"solara": ["sand", "sand", "rubble", "cliff", 3.6],
	"sun": ["rubble", "sand", "rubble", "cliff", 4.0],
}


static func ground_params(pid: String) -> Dictionary:
	var g: Array = GROUND.get(pid, GROUND["pebble"])
	return {"base_a": tex(str(g[0]) + "_a"), "base_n": tex(str(g[0]) + "_n"),
		"veg_a": tex(str(g[1]) + "_a"), "veg_n": tex(str(g[1]) + "_n"),
		"rub_a": tex(str(g[2]) + "_a"), "rub_n": tex(str(g[2]) + "_n"),
		"cli_a": tex(str(g[3]) + "_a"), "cli_n": tex(str(g[3]) + "_n"),
		"noise3": noise3(), "tile": 1.0 / float(g[4])}


const FLOOD := """
global uniform sampler2D sw_flood : filter_linear, repeat_disable;
global uniform sampler2D sw_flood_prev : filter_linear, repeat_disable;
global uniform vec3 sw_flood_c;
global uniform vec3 sw_flood_t1;
global uniform vec3 sw_flood_t2;
global uniform vec4 sw_flood_k;
// flood water on the land (FloodSim): r surface, g depth (dry: -damp, or -2 - damp), b a flow
vec4 flood_at(vec3 p) {
	if (sw_flood_k.y < 0.5) { return vec4(0.0, -2.0, 0.0, 0.0); }
	vec3 q = normalize(p) * sw_flood_k.z - sw_flood_c;
	vec2 uv = vec2(dot(q, sw_flood_t1), dot(q, sw_flood_t2)) / sw_flood_k.x + 0.5;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { return vec4(0.0, -2.0, 0.0, 0.0); }
	return mix(textureLod(sw_flood_prev, uv, 0.0), textureLod(sw_flood, uv, 0.0), sw_flood_k.w);
}
float flood_damp(vec4 f) { return f.g > 0.0 ? 1.0 : (f.g > -1.5 ? -f.g : clamp(-f.g - 2.0, 0.0, 1.0)); }
"""

## (Dec 26) The shadows of the clouds wander over the land: the clouds' own picture (CLOUDS, dens()), looked up
## where the ray to the sun leaves the planet. 1 = in the sun. Measured against the place where you stand, whose
## shade the sunlight itself has already (SphereWorld), so animals and trees next to you fit too.
## sw_sky / sw_land: the light from above and from below (the soft sky of SpaceSky, for those who work out
## their own shade)
const CLOUDF := """
global uniform vec4 sw_cloud;      // how far the clouds have drifted, from which density on they are, how dark their shadow is, radius of their shell
global uniform vec4 sw_sun;        // towards the sun; w = the shade where you stand
global uniform vec3 sw_sky;
global uniform vec3 sw_land;
float cloud_shade(vec3 p, sampler3D n3) {
	if (sw_cloud.z < 0.01) { return 1.0; }
	float b = dot(p, sw_sun.xyz);
	vec3 d = (p + sw_sun.xyz * (sqrt(max(b * b - dot(p, p) + sw_cloud.w * sw_cloud.w, 0.0)) - b)) / sw_cloud.w;
	vec3 q = d * 0.83 + vec3(sw_cloud.x, sw_cloud.x * 0.3, sw_cloud.x * 0.7);
	float k = textureLod(n3, q, 0.0).r * 0.68 + textureLod(n3, q * 2.7 + 0.31, 0.0).r * 0.32 - 0.09;
	return (1.0 - sw_cloud.z * smoothstep(sw_cloud.y - 0.03, sw_cloud.y + 0.13, k)) / sw_sun.w;
}
"""

# ================================================================== the ground
## Vertex colour = the planet's colour here (alpha: 1 soil .. 0 bare rock), UV.x = how much is
## grown over, UV.y = 1 in a dry hollow below sea level, UV2 = metres along the cube face.
## Each layer (soil, plants, loose stones, cliff) is only read where it shows.
const TERRAIN := """
shader_type spatial;
render_mode ambient_light_disabled, cull_disabled;
uniform sampler2D base_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D veg_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D veg_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D rub_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rub_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D cli_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cli_n : filter_linear_mipmap, repeat_enable;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform float tile = 0.3;
uniform vec4 rock_color : source_color = vec4(0.4, 0.38, 0.36, 1.0);
uniform float rock_mix = 0.6;
uniform float planet_r = 100.0;
uniform float water_h = -999.0;
uniform float shore = 0.0;
uniform float bump = 0.35;
uniform float roughness = 0.9;
uniform float glint = 0.0;
uniform float ice = 0.0;
uniform float wet_sheen = 0.0;
uniform float rock_spec = 0.5;
uniform vec4 glow_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);   // glowing veins in the soil (fungus threads, embers)
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec4 amb_color : source_color = vec4(0.6, 0.6, 0.7, 1.0);
uniform float amb_day = 0.6;
uniform float amb_night = 0.07;
global uniform float sw_wet;
global uniform float sw_snow;
global uniform vec3 sw_player;
global uniform vec3 sw_capsule;
global uniform vec4 sw_beast0;
global uniform vec4 sw_beast1;
global uniform vec4 sw_beast2;
global uniform vec4 sw_beast3;
global uniform vec4 sw_beast4;
global uniform vec4 sw_beast5;
""" + FLOOD + CLOUDF + """
varying vec3 wp;
varying vec3 wn;
varying float v_shade;
// how much of the sky a body of radius w that stands at b takes from the ground at p
float under(vec3 p, vec4 b) {
	vec3 a = p - b.xyz;
	float w = b.w * 0.75 + 0.02;
	return 1.0 - 0.62 * step(0.001, b.w) / (1.0 + dot(a, a) * dot(a, a) / (w * w * w * w));
}
const float DEC = 2.381;       // the pictures hold colour / average x 0.42
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_shade = cloud_shade(wp, noise3);
}
void fragment() {
	vec3 up = normalize(wp);
	vec3 gn = normalize(wn);
	float slope = 1.0 - clamp(dot(gn, up), 0.0, 1.0);
	float h = length(wp) - planet_r;
	float cam_d = length(VERTEX);
	// big soft patches, so the repeating pictures never show
	vec3 m1 = texture(noise3, wp * 0.021).rgb;
	vec3 m2 = texture(noise3, wp * 0.13).rgb;
	float macro = m1.b * 0.6 + m2.b * 0.4;
	vec2 uv = UV2 * tile;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	// (Dec 25: read with plain texture() inside the branches, much cheaper on small graphics chips than
	// textureGrad(). Where a branch begins its layer counts 2 %: a wrong mip level there never shows)
	// directions along the face, for the bumps
	vec3 pdx = dFdx(wp);
	vec3 pdy = dFdy(wp);
	vec3 T = pdx * dy.y - pdy * dx.y;
	vec3 B = pdy * dx.x - pdx * dy.x;
	float det = sign(dx.x * dy.y - dy.x * dx.y);
	T = normalize(T * det + vec3(1e-7));
	B = normalize(B * det + vec3(1e-7));
	float bare = 1.0 - COLOR.a;
	float veg = clamp(UV.x, 0.0, 1.0);
	// --- how much of each layer
	float w_cli = smoothstep(0.17, 0.36, slope + (m2.g - 0.5) * 0.12) * step(0.001, rock_mix);
	float w_rub = clamp(max(bare * 1.1, smoothstep(0.08, 0.2, slope) * 0.75), 0.0, 1.0) * (1.0 - w_cli);
	float w_veg = veg * (1.0 - w_cli) * (1.0 - w_rub * 0.85);
	float w_base = max(0.0, 1.0 - w_cli - w_rub - w_veg);
	vec4 A = vec4(0.0);
	vec4 N = vec4(0.0);
	float sumw = 0.0;
	vec3 tinted = vec3(0.0);
	vec3 soilc = COLOR.rgb;
	vec3 stonec = mix(rock_color.rgb, COLOR.rgb, 0.4);
	vec3 bn = vec3(0.0);
	bool deep_floor = shore > 0.5 && water_h - h > 6.5 && cam_d > 7.0;
	if (deep_floor) { w_veg = 0.0; w_rub = 0.0; w_cli = 0.0; w_base = 0.0; tinted = soilc * 0.9; sumw = 1.0; N = vec4(0.5, 0.5, 0.8, 1.0); A.a = 0.5; }
	if (w_base > 0.02) {
		vec4 a = texture(base_a, uv);
		vec4 a2 = texture(base_a, uv.yx * 0.27 + 0.37);
		vec4 n = texture(base_n, uv);
		float w = w_base * (0.25 + a.a);
		tinted += soilc * a.rgb * DEC * mix(1.0, a2.g * DEC, 0.55) * w;
		N += n * w;
		A.a += a.a * w;
		sumw += w;
	}
	if (w_veg > 0.02) {
		vec4 a = texture(veg_a, uv * 1.13 + 0.21);
		vec4 a2 = texture(veg_a, uv.yx * 0.31);
		vec4 n = texture(veg_n, uv * 1.13 + 0.21);
		float w = w_veg * (0.3 + a.a);
		tinted += COLOR.rgb * a.rgb * DEC * mix(1.0, a2.g * DEC, 0.5) * w;
		N += n * w;
		A.a += a.a * w;
		sumw += w;
	}
	if (w_rub > 0.02) {
		vec2 ru = uv * 0.8 + 0.11;
		vec4 a = texture(rub_a, ru);
		vec4 n = texture(rub_n, ru);
		float w = w_rub * (0.2 + a.a * 1.4);
		tinted += stonec * a.rgb * DEC * (0.55 + 0.45 * n.a) * w;
		N += n * w;
		A.a += a.a * w;
		sumw += w;
	}
	vec3 cn = gn;
	if (w_cli > 0.02) {
		// cliffs: two upright pictures whose layers lie level all around the planet
		vec3 eas = normalize(T - up * dot(T, up));
		vec3 nor = normalize(cross(up, eas));
		float we = pow(abs(dot(gn, nor)), 3.0) + 1e-3;
		float wf = pow(abs(dot(gn, eas)), 3.0) + 1e-3;
		we = we / (we + wf);
		float ct = tile * 0.62;
		// (the layers rise and fall: a smooth wave worked out here - read from the noise picture its
		// 256 steps showed as little stairs on near rock)
		float hv = -h * ct + 0.22 * sin(dot(wp, vec3(0.21, 0.13, -0.17)) + 1.5 * sin(dot(wp, vec3(-0.12, 0.25, 0.18))));
		vec2 c1 = vec2(UV2.x * ct, hv);
		vec2 c2 = vec2(UV2.y * ct + 0.4, hv);
		vec4 a = texture(cli_a, c1) * we + texture(cli_a, c2) * (1.0 - we);
		vec4 n = texture(cli_n, c1) * we + texture(cli_n, c2) * (1.0 - we);
		float w = w_cli * (0.35 + a.a * 1.3);
		vec3 rc = mix(rock_color.rgb, COLOR.rgb, 0.25 + 0.35 * m1.r);
		tinted += rc * a.rgb * DEC * (0.5 + 0.5 * n.a) * (0.82 + 0.36 * macro) * w;
		vec2 cxy = (n.xy * 2.0 - 1.0);
		vec3 side = eas * we + nor * (1.0 - we);
		cn = normalize(gn + (side * cxy.x + up * cxy.y) * 1.25);
		N += vec4(0.5, 0.5, n.b, n.a) * w;
		A.a += a.a * w;
		sumw += w;
	}
	tinted /= max(sumw, 0.001);
	N /= max(sumw, 0.001);
	float hgt = A.a / max(sumw, 0.001);
	vec3 col = tinted * (0.78 + 0.44 * macro);
	float ao = mix(1.0, N.a, 0.85);
	float rgh = N.b * mix(1.0, roughness, 0.6);
	// --- the sea shore: wet dark sand, a thin line of foam
	float wet = 0.0;
	float dry_hole = clamp(UV.y, 0.0, 1.0);
	if (shore > 0.5 && dry_hole < 0.5) {
		wet = 1.0 - smoothstep(0.0, 1.1, h - water_h + (m2.b - 0.5) * 0.5);
		col *= 1.0 - 0.42 * wet;
		float line = water_h + 0.16 + sin(TIME * 0.9 + m1.b * 9.0) * 0.12;
		float foam = (1.0 - smoothstep(0.0, 0.05, abs(h - line))) * smoothstep(0.45, 0.65, m2.g);
		col = mix(col, vec3(0.8, 0.82, 0.8), foam * 0.4);
	}
	float fdamp = flood_damp(flood_at(wp));
	if (fdamp > 0.0) {
		col *= 1.0 - 0.38 * fdamp * (1.0 - wet);
		wet = max(wet, fdamp);
	}
	// --- rain: dark and shiny, puddles fill the low places between the stones
	float flat_k = 1.0 - smoothstep(0.04, 0.16, slope);
	float puddle = smoothstep(0.52, 0.42, m2.b + hgt * 0.25) * flat_k * smoothstep(0.3, 0.8, sw_wet) * (1.0 - veg * 0.7);
	float rainwet = sw_wet * (0.6 + 0.4 * flat_k);
	col *= 1.0 - 0.32 * rainwet;
	col = mix(col, col * 0.45 + vec3(0.02, 0.025, 0.03), puddle);
	// --- snow lies on flat places first
	float sn = clamp((1.0 - smoothstep(0.0, 0.25, slope - sw_snow * 0.25)) * smoothstep(0.0, 0.35, sw_snow + hgt * 0.3 - 0.15) * sw_snow * 1.4, 0.0, 1.0);
	col = mix(col, vec3(0.9, 0.93, 0.98), sn);
	// --- under the sea
	float uw = (shore > 0.5) ? clamp(water_h - h, 0.0, 30.0) * (1.0 - dry_hole) : 0.0;
	float caustic = 0.0;
	if (uw > 0.0) {
		col = mix(col, col * vec3(0.32, 0.62, 0.7), clamp(uw / 9.0, 0.0, 0.8));
		float c1 = texture(noise3, wp * 0.16 + vec3(TIME * 0.018, 0.0, TIME * 0.013)).g;
		float c2 = texture(noise3, wp * 0.19 - vec3(TIME * 0.015, TIME * 0.011, 0.0)).g;
		caustic = pow(clamp(1.0 - abs(c1 - c2) * 5.0, 0.0, 1.0), 5.0) * exp(-uw * 0.18) * smoothstep(0.0, 0.3, uw);
	}
	float rock_k = clamp(w_cli + w_rub, 0.0, 1.0);
	// tiny grains that catch the light
	float near_k = 1.0 - smoothstep(4.0, 16.0, cam_d);
	float gr = glint > 0.0 && near_k > 0.0 ? texture(noise3, wp * 2.7).g * texture(noise3, wp.zxy * 3.9).g : 0.0;
	float spark = smoothstep(0.42, 0.56, gr) * glint * near_k;
	float ice_k = ice * (1.0 - rock_k * 0.7) * smoothstep(0.55, 0.75, m2.r) * flat_k;
	rgh = mix(rgh, 0.1 + m2.g * 0.12, ice_k);
	rgh -= wet_sheen * 0.35 * (1.0 - rock_k * 0.5) * (0.5 + 0.5 * macro);
	ALBEDO = mix(col, col * vec3(0.72, 0.92, 1.08), ice_k * 0.6) * 1.14;
	ROUGHNESS = clamp(rgh - wet * 0.5 - rainwet * 0.42 - puddle * 0.5 - spark * 0.7, 0.04, 1.0);
	SPECULAR = clamp(mix(0.25, rock_spec, rock_k) + spark * 0.6 + ice_k * 0.35 + wet * 0.25 + puddle * 0.3, 0.0, 1.0);
	METALLIC = spark * 0.35;
	// --- bumps
	vec2 nxy = (N.xy * 2.0 - 1.0) * bump * 3.4 * (1.0 - puddle) * (1.0 - sn * 0.7) * mix(1.0, 0.55, veg);
	vec3 nw = normalize(mix(gn + T * nxy.x + B * nxy.y, cn, w_cli));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	// --- light from the sky (this ground shades its own night side)
	float dayk = smoothstep(-0.18, 0.3, dot(up, sun_dir));
	float skyk = 0.62 + 0.38 * dot(nw, up);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = ALBEDO * mix(vec3(0.36, 0.46, 0.80) * amb_night, amb_color.rgb * amb_day, dayk) * ao * skyk + vec3(0.5, 0.85, 0.9) * caustic * 0.55 * dayk
		+ amb_color.rgb * fres * (ice_k * 0.3 + puddle * 0.35 + wet * 0.1) * dayk;
	float gl = glow_color.r + glow_color.g + glow_color.b;
	if (gl > 0.0) {
		// thin glowing threads running through the soil, breathing slowly
		float v = abs(texture(noise3, wp * 0.09).b - 0.5) + abs(m2.b - 0.5) * 0.35;
		float th = smoothstep(0.03, 0.0, v) * (1.0 - rock_k);
		EMISSION += glow_color.rgb * th * (0.55 + 0.45 * sin(TIME * 0.8 + m1.b * 20.0)) * mix(1.0, 0.35, dayk);
	}
	// whoever stands here keeps the light of the sky from the ground (soft, all round: no hovering feet)
	if (cam_d < 30.0) {
		float oc = under(wp, vec4(sw_player, 0.34)) * under(wp, vec4(sw_capsule, 1.55)) * under(wp, sw_beast0) * under(wp, sw_beast1)
			* under(wp, sw_beast2) * under(wp, sw_beast3) * under(wp, sw_beast4) * under(wp, sw_beast5);
		EMISSION *= oc;
		ALBEDO *= 0.55 + 0.45 * oc;
	}
	// the hollows between stones and leaves are darker in the sun too
	ALBEDO *= mix(1.0, ao, 0.45) * v_shade;
}
"""

# ================================================================== grass
## Every blade is a real curved blade (after the talk on 'Ghost of Tsushima'): root, height, lean
## and a bend are worked out here from a few numbers in the mesh, so the wind can bend it along
## its whole length. Far away there are fewer, wider blades - the meadow stays closed.
## Mesh: VERTEX = root in the tuft (x, 0, z), UV = (side 0..1, height 0..1), UV2 = (random, height),
## COLOR = (facing, lean, bend, width). Instance colour = the meadow's colour here, a = height.
const WINDF := """
global uniform float sw_wind;
global uniform float sw_wind_t;
global uniform vec3 sw_wind_d;
global uniform float sw_wet;
global uniform float sw_snow;
global uniform vec3 sw_player;
global uniform vec3 sw_capsule;
global uniform vec4 sw_beast0;
global uniform vec4 sw_beast1;
global uniform vec4 sw_beast2;
global uniform vec4 sw_beast3;
global uniform vec4 sw_beast4;
global uniform vec4 sw_beast5;
// animals stand in a trampled patch: the blades lie down around them (xyz = where, w = how wide)
void beast_push(vec3 root, vec3 up, vec4 b, float wild, inout vec3 bend, inout float low_k) {
	vec3 a = root - b.xyz;
	a -= up * dot(a, up) * 0.7;
	float d = length(a) + (wild - 0.5) * b.w * 0.5;
	float k = 1.0 - smoothstep(b.w * 0.55, b.w * 1.15 + 1e-4, d);
	bend += normalize(a + vec3(1e-4)) * k * 1.3;
	low_k *= 1.0 - k * 0.72;
}
void beasts_push(vec3 root, vec3 up, float wild, inout vec3 bend, inout float low_k) {
	beast_push(root, up, sw_beast0, wild, bend, low_k);
	beast_push(root, up, sw_beast1, wild, bend, low_k);
	beast_push(root, up, sw_beast2, wild, bend, low_k);
	beast_push(root, up, sw_beast3, wild, bend, low_k);
	beast_push(root, up, sw_beast4, wild, bend, low_k);
	beast_push(root, up, sw_beast5, wild, bend, low_k);
}
// how far the tip is blown (metres per metre of height), along the ground
vec3 wind_bend(vec3 root, vec3 up, float r) {
	vec3 wd = sw_wind_d - up * dot(sw_wind_d, up);
	wd = normalize(wd + vec3(1e-4));
	float along = dot(root, wd);
	vec3 cr = cross(up, wd);
	float across = dot(root, cr);
	// gusts: broad waves that run over the field with the wind
	float g = sin(along * 0.55 - sw_wind_t * 1.9 + sin(across * 0.23 + sw_wind_t * 0.21) * 1.7);
	g = g * 0.5 + 0.5;
	g = g * g * (3.0 - 2.0 * g);
	float s = min(sw_wind, 2.4);
	float flut = sin(sw_wind_t * (3.2 + r * 2.0) + r * 37.0 + along * 2.1) * (0.03 + 0.045 * s);
	return wd * (0.06 + s * 0.16 + g * (0.10 + s * 0.24) + flut) + cr * sin(sw_wind_t * (2.3 + r) + r * 21.0) * (0.02 + 0.03 * s);
}
"""

const GRASS := """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert_wrap, ambient_light_disabled;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform float height = 0.34;
uniform float width = 0.013;
uniform float reach = 24.0;
uniform vec3 centre = vec3(0.0);       // the middle of the planet (the flat battlefield puts it far below)
uniform float thin_a = 3.2;           // from here to thin_b the blades thin out to `left`
uniform float thin_b = 6.0;
uniform float left = 0.42;
uniform float gloss = 0.16;
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
""" + WINDF + FLOOD + CLOUDF + """
varying vec3 v_n;
varying vec3 v_col;
varying float v_v;
varying float v_s;
varying float v_shade;
void vertex() {
	vec3 root = VERTEX;
	vec3 up = normalize(root - centre);
	float r = UV2.x;
	float v = UV.y;
	float s = UV.x * 2.0 - 1.0;
	float dist = distance(root, CAMERA_POSITION_WORLD);
	// far away: fewer but wider blades
	float thin = smoothstep(thin_a, thin_b, dist);
	float far = smoothstep(thin_b, reach, dist);
	float lim = mix(1.0, left, thin) * mix(1.0, 0.35, far);
	float alive = 1.0 - smoothstep(lim - 0.12, lim, r);
	alive *= 1.0 - smoothstep(reach * 0.78, reach, dist + r * 3.0);
	float H = height * UV2.y * COLOR.a * alive;
	vec3 wd3 = vec3(0.0);
	float ang = r * 6.2831 * 7.0 + UV2.y * 11.0;
	vec3 e1 = normalize(cross(up, vec3(0.31, 0.17, 0.93)));
	vec3 e2 = cross(up, e1);
	vec3 f = e1 * cos(ang) + e2 * sin(ang);
	float lean = 0.18 + 0.75 * fract(r * 17.31);
	vec3 bend = wind_bend(root, up, fract(r * 7.77));
	// you push the blades aside, the capsule presses them flat
	vec3 aw = root - sw_player;
	aw -= up * dot(aw, up) * 0.6;
	float pd = length(aw);
	float push = 1.0 - smoothstep(0.12, 0.62, pd);
	bend += normalize(aw + vec3(1e-4)) * push * 1.5;
	H *= 1.0 - push * 0.45;
	beasts_push(root, up, fract(r * 57.3), bend, H);
	float cd = distance(root, sw_capsule);
	H *= mix(0.16, 1.0, smoothstep(0.9, 1.7, cd));
	vec4 fl = flood_at(root);
	if (fl.g > 0.02) {
		vec3 fv = sw_flood_t1 * fl.b + sw_flood_t2 * fl.a;
		bend += fv * 0.35 * clamp(fl.g * 3.0, 0.0, 1.0);
	}
	vec3 p1 = up * H * 0.62 + (f * lean * 0.12 + bend * 0.30) * H;
	vec3 tip = f * lean * 0.62 + bend;
	float tl = length(tip);
	// a bent blade keeps its length: the further it leans, the lower its tip
	vec3 p2 = (up * inversesqrt(1.0 + tl * tl) + tip * inversesqrt(1.0 + tl * tl)) * H;
	vec3 P = 2.0 * (1.0 - v) * v * p1 + v * v * p2;
	vec3 D = normalize(2.0 * (1.0 - v) * p1 + 2.0 * v * (p2 - p1) + up * 1e-4);
	vec3 side = normalize(cross(D, f) + e1 * 1e-4);
	vec3 toc = normalize(CAMERA_POSITION_WORLD - root);
	vec3 n = normalize(cross(side, D));
	// a blade seen edge-on turns a little towards you (else the meadow flickers and looks thin)
	vec3 vs = normalize(cross(D, toc) + e1 * 1e-4);
	vs *= sign(dot(vs, side) + 1e-5);
	side = normalize(mix(side, vs, 0.45 * (1.0 - abs(dot(n, toc)))));
	float w = width * (0.7 + 0.7 * fract(r * 5.3)) * (1.0 + thin * 0.6 + far * 1.5) * mix(0.75, 1.0, COLOR.a);
	w *= (0.55 + 0.45 * smoothstep(0.0, 0.25, v)) * (1.0 - v * v * v * 0.92);
	VERTEX = root + P + side * s * w * step(0.001, alive) - up * 0.02;
	n = dot(n, toc) < 0.0 ? -n : n;
	n = normalize(n + side * s * 0.55 * sign(dot(cross(side, D), toc)));
	// lit mostly like the ground it grows on: a calm, soft meadow
	v_n = normalize(mix(n, up, 0.52 + 0.25 * far));
	NORMAL = v_n;
	v_v = v;
	v_s = s;
	float var = fract(r * 91.7);
	vec3 c = COLOR.rgb * (0.78 + 0.44 * var);
	float green = clamp((c.g - c.r) / max(c.g, 1e-3) * 4.0, 0.0, 1.0);   // (dry grass is straw, not yellow)
	c = mix(c, c * mix(vec3(0.72, 0.66, 0.60), vec3(1.35, 1.12, 0.55), green), smoothstep(0.86, 1.0, fract(r * 33.3)) * 0.8);   // some dry blades
	c = mix(c, vec3(0.9, 0.94, 1.0), sw_snow * 0.75 * smoothstep(0.35, 1.0, v));
	v_col = c * (1.0 + 0.16 * dot(bend, bend));
	v_shade = cloud_shade(root, noise3);
}
void fragment() {
	// dark and shaded at the root, light at the tip
	float k = smoothstep(0.0, 0.85, v_v);
	vec3 c = v_col * mix(0.78, 1.82, k);
	float green = clamp((v_col.g - v_col.r) / max(v_col.g, 1e-3) * 4.0, 0.0, 1.0);
	c = mix(c, c * mix(vec3(1.0, 0.98, 0.94), vec3(1.16, 1.12, 0.72), green), v_v * v_v * 0.55);
	c *= 1.0 - 0.18 * (1.0 - abs(v_s)) * (1.0 - v_v);            // the fold along the middle
	c *= 1.0 - sw_wet * 0.22;
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz);
	BACKLIGHT = c * mix(vec3(0.42, 0.40, 0.34), vec3(0.75, 0.85, 0.35), green) * k;
	ROUGHNESS = mix(0.72, 0.42, k) - sw_wet * 0.25;
	SPECULAR = gloss * k + sw_wet * 0.25;
	// the light of the sky: the tips stand in it, down between the blades it hardly gets (Dec 26: a meadow has
	// depth now; it used to be equally bright all the way down)
	EMISSION = glow.rgb * smoothstep(0.35, 1.0, v_v) + c * mix(sw_land, sw_sky, 0.55 + 0.45 * k) * (0.30 + 0.78 * k);
	ALBEDO *= v_shade * (0.68 + 0.32 * k);
	BACKLIGHT *= v_shade;
}
"""

# ================================================================== needles
## (Dec 24) The ground cover of worlds without water: stiff needles of ice, metal or glass. Same tufts
## as the grass (UV2.x = which blade, UV2.y = height), but hard, straight, with two shining sides;
## lay > 0: thin glass hair combed flat by the wind (Pele's hair - it really grows on volcanoes).
const NEEDLE := """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform float height = 0.2;
uniform float width = 0.006;
uniform float reach = 24.0;
uniform vec3 centre = vec3(0.0);
uniform float thin_a = 3.2;
uniform float thin_b = 6.0;
uniform float left = 0.42;
uniform float clear = 0.6;
uniform float lay = 0.0;
uniform float shine = 0.7;
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
global uniform float sw_wind_t;
global uniform vec3 sw_player;
global uniform vec3 sw_capsule;
global uniform float sw_snow;
""" + CLOUDF + """
varying vec3 v_n;
varying vec3 v_col;
varying float v_v;
varying float v_r;
void vertex() {
	vec3 root = VERTEX;
	vec3 up = normalize(root - centre);
	float r = UV2.x;
	float v = UV.y;
	float s = UV.x * 2.0 - 1.0;
	float dist = distance(root, CAMERA_POSITION_WORLD);
	float thin = smoothstep(thin_a, thin_b, dist);
	float far = smoothstep(thin_b, reach, dist);
	float lim = mix(1.0, left, thin) * mix(1.0, 0.35, far);
	float alive = 1.0 - smoothstep(lim - 0.12, lim, r);
	alive *= 1.0 - smoothstep(reach * 0.78, reach, dist + r * 3.0);
	float H = height * UV2.y * COLOR.a * alive * (0.55 + 0.9 * fract(r * 41.3));
	float ang = r * 6.2831 * 7.0 + UV2.y * 11.0;
	vec3 e1 = normalize(cross(up, vec3(0.31, 0.17, 0.93)));
	vec3 e2 = cross(up, e1);
	vec3 f = e1 * cos(ang) + e2 * sin(ang);
	float lean = 0.12 + 0.85 * fract(r * 17.31);
	// broken where you walk, and under the capsule
	vec3 aw = root - sw_player;
	aw -= up * dot(aw, up) * 0.6;
	H *= mix(0.30, 1.0, smoothstep(0.10, 0.48, length(aw)));
	H *= mix(0.12, 1.0, smoothstep(0.9, 1.7, distance(root, sw_capsule)));
	vec3 d1 = normalize(up + f * lean);
	vec3 comb = normalize(e1 + e2 * 0.35 * sin(dot(root, vec3(0.31, 0.17, 0.23)) * 1.7) + f * 0.35);
	vec3 P = d1 * v;
	if (lay > 0.0) {
		float w = 0.04 * sin(sw_wind_t * 1.7 + r * 30.0) * v;
		P = mix(P, comb * (v * 1.25) + up * (sin(v * 2.6) * 0.34 + w), lay);
	}
	P *= H;
	vec3 D = normalize(d1 + comb * lay);
	vec3 toc = normalize(CAMERA_POSITION_WORLD - root);
	vec3 side = normalize(cross(D, toc) + e1 * 1e-4);
	float w2 = width * (0.6 + 0.9 * fract(r * 5.3)) * (1.0 + thin * 0.5 + far * 1.4);
	w2 *= mix(1.0 - 0.45 * v, 1.0, 0.0) * step(v, 0.99);
	VERTEX = root + P + side * s * w2 * step(0.001, alive) - up * 0.015;
	// two sides of a crystal: one lit, one in the shade
	vec3 nf = normalize(toc - D * dot(toc, D));
	v_n = normalize(nf + side * (s > 0.0 ? 0.9 : -0.9) + up * 0.45);
	NORMAL = v_n;
	v_v = v;
	v_r = r;
	v_col = COLOR.rgb * (0.80 + 0.40 * fract(r * 91.7)) * mix(1.0, cloud_shade(root, noise3), 0.8);
}
void fragment() {
	float k = smoothstep(0.0, 0.8, v_v);
	vec3 n = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz);
	NORMAL = n;
	vec3 c = v_col * mix(0.50, 1.36, k);                 // (clear and dark at the foot, light at the tip)
	c = mix(c, vec3(0.86, 0.90, 0.96), sw_snow * 0.35 * k);
	ALBEDO = c;
	BACKLIGHT = c * clear * 0.6;
	ROUGHNESS = mix(0.45, 0.14, shine);
	SPECULAR = 0.3 + 0.6 * shine;
	float gl = pow(fract(v_r * 57.0 + dot(VIEW, n) * 2.0), 24.0);
	EMISSION = c * gl * shine * 0.9 * k + glow.rgb * smoothstep(0.45, 1.0, v_v) * (0.55 + 0.45 * sin(TIME * 2.4 + v_r * 60.0));
}
"""

# ================================================================== flowers
## Real petals: vertex colour, alpha 1 = petal (takes the plant's own colour: INSTANCE_CUSTOM),
## 0 = stem and leaves. UV.y = height on the plant (0 ground .. 1 top).
const FLOWER := """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert_wrap;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform float tall = 0.4;
uniform float reach = 20.0;
uniform vec3 centre = vec3(0.0);
uniform float glow = 0.0;
""" + WINDF + CLOUDF + """
varying float v_p;
varying vec3 v_tint;
varying vec3 v_nn;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 up = normalize(root - centre);
	float r = fract(dot(root, vec3(3.17, 5.31, 7.73)));
	float v = UV.y;
	float dist = distance(root, CAMERA_POSITION_WORLD);
	float alive = 1.0 - smoothstep(reach * 0.75, reach, dist + r * 2.0);
	vec3 bend = wind_bend(root, up, r) * 0.75;
	vec3 aw = root - sw_player;
	aw -= up * dot(aw, up) * 0.6;
	float push = 1.0 - smoothstep(0.1, 0.5, length(aw));
	bend += normalize(aw + vec3(1e-4)) * push * 1.2;
	float hh = dot(VERTEX - root, up);
	float low = 1.0;
	beasts_push(root, up, r, bend, low);
	VERTEX += bend * hh * v - up * min(dot(bend, bend), 2.2) * hh * v * 0.35;
	VERTEX = root + (VERTEX - root) * alive * low * mix(0.15, 1.0, smoothstep(0.8, 1.5, distance(root, sw_capsule)));
	v_p = COLOR.a;
	v_tint = INSTANCE_CUSTOM.rgb;
	COLOR.rgb *= mix(1.0, cloud_shade(root, noise3), 0.8);
	v_nn = NORMAL;
	NORMAL = normalize(mix(NORMAL, up, 0.35));
}
void fragment() {
	vec3 c = mix(COLOR.rgb, COLOR.rgb * v_tint, v_p);
	ALBEDO = mix(c * (1.0 - sw_wet * 0.15), vec3(0.93, 0.95, 1.0), sw_snow * 0.5);
	BACKLIGHT = c * mix(0.25, 0.75, v_p);
	ROUGHNESS = 0.6 - sw_wet * 0.3;
	SPECULAR = 0.3;
	EMISSION = c * v_p * glow;
}
"""

# ================================================================== leaves
## Leaf cards with rendered leaves: colour + alpha, normal map (rg) and how much light shines
## through (b). NORMAL of the mesh = away from the middle of the crown (soft, round crowns).
const FOLIAGE := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ntex : hint_normal, filter_linear_mipmap;
uniform float has_n = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float recolor = 0.0;          // 1 = not a green plant: only light and dark of the picture, in `tint`
uniform float sway = 0.08;
uniform float base_dark = 0.45;
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
""" + WINDF + FLOOD + CLOUDF + """
varying float gust_v;
varying float hue_v;
varying float deep_v;          // 1 = on top of the crown, in the light .. 0 = underneath, in its own shade
varying float v_shade;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_shade = cloud_shade(o, noise3);
	deep_v = smoothstep(-0.65, 0.75, dot(normalize(mat3(MODEL_MATRIX) * NORMAL), normalize(w + vec3(1e-4))));
	float tipk = 1.0 - UV.y;
	mat3 inv = inverse(mat3(MODEL_MATRIX));
	vec4 fl = flood_at(o);
	if (fl.g > 0.02) {
		vec3 fv = sw_flood_t1 * fl.b + sw_flood_t2 * fl.a;
		float fs = clamp(length(fv) * 0.3, 0.0, 1.0) * clamp(fl.g * 2.5, 0.2, 1.0);
		vec3 bend = (length(fv) > 0.01 ? normalize(fv) : vec3(0.0)) * fs * 0.6 - normalize(w) * fs * 0.25;
		VERTEX += inv * (bend * tipk);
	}
	// the whole plant leans and rocks with the wind, every leaf flutters a little on its own
	float ph = dot(o, vec3(0.31, 0.27, 0.23));
	vec3 up = normalize(w + vec3(1e-4));
	vec3 wd = normalize(sw_wind_d - up * dot(sw_wind_d, up) + vec3(1e-4));
	float s = min(sw_wind, 2.4);
	float gust = 0.5 + 0.5 * sin(dot(o, wd) * 0.35 - sw_wind_t * 1.3 + ph * 0.2);
	gust = gust * gust * (3.0 - 2.0 * gust);
	gust_v = gust * clamp(sw_wind, 0.0, 1.0);
	float tall = clamp(length(w - o) * 0.5, 0.0, 2.0);
	vec3 mv = wd * (s * 0.10 + gust * (0.06 + s * 0.16) + sin(sw_wind_t * 1.4 + ph) * 0.05 * (0.3 + s)) * tall;
	float a = sw_wind_t * 2.6 + dot(w, vec3(2.9, 2.3, 2.7));
	mv += vec3(sin(a), sin(a * 1.31 + 1.0) * 0.6, cos(a * 0.83)) * (0.012 + 0.02 * s) * tipk;
	VERTEX += inv * (mv * sway * 5.0 * mix(0.4, 1.0, tipk));
	vec3 away = w - sw_player;
	float d = length(away);
	if (d < 0.9) { VERTEX += inv * (normalize(away) * (0.9 - d) * 0.5 * tipk); }
	vec3 cv = w - sw_capsule;
	float cd = length(cv);
	if (cd < 1.1) {
		vec3 cu = normalize(sw_capsule);
		vec3 flat_v = cv - cu * dot(cv, cu);
		VERTEX += inv * ((normalize(flat_v + cu * 0.001) * 0.35 - cu * 0.6) * (1.1 - cd) * tipk);
	}
	hue_v = fract(sin(dot(floor(o * 1.7), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}
void fragment() {
	vec4 c = texture(tex, UV);
	float lod_fix = clamp(length(fwidth(UV)) * 60.0, 0.0, 1.0);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.45, 0.22, lod_fix);
	vec3 leaf = c.rgb;
	float lum = dot(leaf, vec3(0.3, 0.59, 0.11));
	leaf = mix(leaf, vec3(lum) * 4.2, recolor) * tint.rgb * COLOR.rgb;
	// every plant its own green: some fresher, some deeper, some a little yellow
	leaf *= mix(vec3(1.0), mix(vec3(0.82, 0.95, 0.9), vec3(1.18, 1.06, 0.78), hue_v), 1.0 - recolor);
	leaf *= mix(mix(base_dark, 1.0, 1.0 - UV.y), 1.0, has_n * 0.6) * (1.0 - sw_wet * 0.2);
	leaf *= 1.0 + gust_v * 0.18 * (1.0 - UV.y);
	// (Dec 26) a crown is a body: its underside and its middle lie in the shade of the leaves above (far trees
	// were flat, pale paper before)
	leaf *= mix(0.40, 1.0, deep_v);
	vec3 nm = texture(ntex, UV).rgb;
	float thru = mix(0.5, nm.b, has_n);
	vec3 n = normalize(NORMAL);
	if (has_n > 0.5) {
		vec2 q = (nm.rg * 2.0 - 1.0) * (FRONT_FACING ? 1.0 : -1.0);
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		vec2 ux = dFdx(UV);
		vec2 uy = dFdy(UV);
		vec3 T = normalize(px * uy.y - py * ux.y + vec3(1e-6));
		vec3 B = -normalize(py * ux.x - px * uy.x + vec3(1e-6));
		float dt = sign(ux.x * uy.y - uy.x * ux.y);
		n = normalize(n + (T * q.x + B * q.y) * dt * 0.75);
	}
	NORMAL = n;
	ALBEDO = mix(leaf * 1.08, vec3(0.92, 0.95, 1.0), sw_snow * 0.55 * (1.0 - UV.y * 0.5)) * mix(1.0, v_shade, 0.8);
	BACKLIGHT = leaf * vec3(0.85, 0.98, 0.42) * thru * mix(0.86, 0.72, recolor) * v_shade;
	// (from further away the glint of a leaf is smaller than a pixel: whole trees against the sun turned white)
	float glk = 1.0 - 0.9 * smoothstep(3.0, 14.0, -VERTEX.z);
	ROUGHNESS = mix(0.80, 0.52, glk) - sw_wet * 0.32 * glk;
	SPECULAR = (0.38 + sw_wet * 0.3) * glk;
	EMISSION = glow.rgb * smoothstep(0.02, 0.5, lum) * (0.85 + 1.5 * smoothstep(0.6, 1.0, lum));     // (the bright parts of the picture glow)
}
"""

# ================================================================== fungi, soft plants
## Mushrooms: vertex colour (rgb) with mottled skin, light shining through the thin cap, fine
## gills underneath (UV2.x = 1, UV.x = around the cap), a glow that breathes. COLOR.a = how much
## of the glow this part gives off.
const FUNGUS := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float energy = 1.0;
uniform float gill_n = 72.0;
uniform float shine = 0.35;
uniform float fibre = 0.0;          // fine lines from the middle of the cap to its rim
global uniform float sw_wind;
global uniform float sw_wind_t;
global uniform float sw_wet;
global uniform float sw_snow;
varying vec3 lp;
varying float ph;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[1].xyz);
	lp = VERTEX * sc;
	ph = dot(o, vec3(0.7, 0.5, 0.9));
	float k = 0.012 * (0.4 + sw_wind) * VERTEX.y;
	VERTEX.x += sin(sw_wind_t * 1.1 + ph) * k;
	VERTEX.z += cos(sw_wind_t * 0.9 + ph * 1.3) * k;
}
void fragment() {
	vec3 n1 = texture(noise3, lp * 0.55 + ph).rgb;
	vec3 n2 = texture(noise3, lp * 2.3 + ph).rgb;
	vec3 c = COLOR.rgb * tint.rgb * (0.66 + 0.40 * n1.b + 0.28 * n2.g);
	// (Dec 25) skin, not paint: softer whites, reds that are never pure, older darker patches
	c = mix(vec3(dot(c, vec3(0.30, 0.55, 0.15))), c, 0.86);
	c *= 0.98 / (1.0 + 0.85 * max(c.r, max(c.g, c.b)));
	c *= mix(1.0, 0.62, smoothstep(0.56, 0.74, n1.g * 0.6 + n2.r * 0.4));
	float gill = UV2.x;
	float fb = texture(noise3, vec3(UV.x * 26.0, UV.y * 0.8, 0.3)).r; float fb2 = texture(noise3, vec3(UV.x * 61.0, UV.y * 1.7, 0.7)).r;
	c *= 1.0 + fibre * (1.0 - gill) * ((fb + fb2 - 1.0) * 1.6);
	float g = 0.5 + 0.5 * cos(UV.x * 6.2831 * gill_n);
	float g2 = 0.5 + 0.5 * cos(UV.x * 6.2831 * gill_n * 2.0);
	// far away the gills are too fine to draw: their average, no flickering holes
	float px = fwidth(UV.x) * gill_n;
	g = mix(g, 0.5, smoothstep(0.18, 0.45, px));
	g2 = mix(g2, 0.5, smoothstep(0.09, 0.22, px));
	float line = mix(g, g2, smoothstep(0.45, 0.75, UV.y));
	c *= mix(1.0, 0.35 + 0.75 * line, gill);
	float fr = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = mix(c * (1.0 - sw_wet * 0.2), vec3(0.92, 0.95, 1.0), sw_snow * 0.6);
	BACKLIGHT = c * vec3(1.0, 0.72, 0.62) * 0.5;
	ROUGHNESS = clamp(0.62 - shine * 0.5 + (n2.b - 0.5) * 0.3 - sw_wet * 0.35, 0.08, 1.0);
	SPECULAR = 0.35 + shine * 0.3;
	RIM = 0.25;
	RIM_TINT = 0.6;
	float br = 0.72 + 0.28 * sin(TIME * 0.9 + ph * 3.0);
	EMISSION = glow.rgb * energy * COLOR.a * br * mix(0.65 + 0.7 * n1.b, 0.25 + 1.3 * line, gill) + c * fr * 0.10;
}
"""

# ================================================================== the sky
## Seen from the ground: deep blue overhead, pale haze at the horizon, a warm glow round the sun,
## red and gold evenings with a rose band opposite the sun, stars at night. Seen from high above
## it turns into the thin glowing rim of the planet.
const SKY := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec4 sky_color : source_color = vec4(0.3, 0.5, 0.9, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform vec4 dusk_color : source_color = vec4(1.0, 0.45, 0.16, 1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float planet_r = 100.0;
uniform float atmo_r = 140.0;
uniform float density = 1.0;
uniform float gloom = 0.0;             // a storm: the whole sky is one dark ceiling
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
vec2 hit(vec3 o, vec3 d, float r) {
	float b = dot(o, d);
	float c = dot(o, o) - r * r;
	float h = b * b - c;
	if (h < 0.0) { return vec2(-1.0, -1.0); }
	h = sqrt(h);
	return vec2(-b - h, -b + h);
}
void fragment() {
	vec3 o = CAMERA_POSITION_WORLD;
	vec3 d = normalize(wp - o);
	float alt = (length(o) - planet_r) / (atmo_r - planet_r);
	float inside = 1.0 - smoothstep(0.45, 1.05, alt);
	vec3 col = vec3(0.0);
	float al = 0.0;
	if (inside > 0.0) {
		vec3 up = normalize(o);
		float mu = dot(d, up);
		float sm = dot(up, sun_dir);
		float day = smoothstep(-0.20, 0.16, sm);
		// the horizon of a small planet lies a little below eye level - and far below it once you fly
		float am = length(o) - planet_r - 2.0;
		float dp = mix(0.06, sqrt(max(0.0, 1.0 - pow(planet_r / length(o), 2.0))), smoothstep(2.5, 14.0, am));
		float mu2 = (mu + dp) * (1.0 - 0.45 * smoothstep(0.06, 0.6, dp));
		float m = log(1.0 + exp(mu2 * 14.0)) / 14.0;
		float hz = exp(-m * 3.6);
		float sd = max(dot(d, sun_dir), 0.0);
		vec3 zen = sky_color.rgb * 0.95;
		vec3 c = mix(zen, horizon_color.rgb * 1.3, hz * 0.94);
		// morning and evening
		float dusk = smoothstep(0.38, 0.02, sm) * smoothstep(-0.30, -0.02, sm);
		float side = dot(normalize(d - up * mu + vec3(1e-4)), normalize(sun_dir - up * sm + vec3(1e-4))) * 0.5 + 0.5;
		vec3 dk = mix(vec3(0.34, 0.22, 0.42), dusk_color.rgb * 1.15, pow(max(side, 0.0), 1.6));
		c = mix(c, mix(zen * vec3(0.55, 0.5, 0.75), dk, pow(hz, 0.7)), dusk * 0.88);
		// the glow round the sun
		float warm = 1.0 - smoothstep(0.0, 0.5, sm);
		vec3 sunc = mix(vec3(1.0, 0.96, 0.86), dusk_color.rgb, warm * 0.8);
		c += sunc * (pow(sd, 6.0) * 0.14 + pow(sd, 32.0) * 0.28 + pow(sd, 260.0) * 0.9) * (0.4 + 0.6 * day);
		if (gloom > 0.0) {
			vec3 g = mix(vec3(dot(c, vec3(0.3, 0.55, 0.15))), horizon_color.rgb * 0.9, 0.35);
			c = mix(c, g * mix(0.40, 0.62, hz), gloom * 0.92);
		}
		vec3 night = mix(vec3(0.011, 0.019, 0.052), sky_color.rgb * 0.15 + vec3(0.028, 0.046, 0.102), hz);
		c = mix(night, c, day);
		// thin air (Pebble) or below the horizon: more of space, or the haze
		col = c;
		al = mix(0.16 + hz * 0.62, 0.985, day) * mix(density, 1.0, hz * density);
	}
	if (inside < 1.0) {
		vec2 a = hit(o, d, atmo_r);
		float sh = 0.0;
		vec3 rc = vec3(0.0);
		if (a.y > 0.0) {
			float t0 = max(a.x, 0.0);
			float t1 = a.y;
			vec2 p = hit(o, d, planet_r);
			if (p.x > 0.0) { t1 = min(t1, p.x); }
			float len = max(t1 - t0, 0.0);
			float thick = atmo_r - planet_r;
			vec3 mm = o + d * (t0 + t1) * 0.5;
			float hgt = clamp((length(mm) - planet_r) / thick, 0.0, 1.0);
			float light = clamp(dot(normalize(mm), sun_dir) * 1.5 + 0.3, 0.0, 1.0);
			float amount = 1.0 - exp(-len / thick * density * (1.7 - hgt));
			rc = mix(horizon_color.rgb, sky_color.rgb, clamp(hgt * 1.4 + (1.0 - amount) * 0.4, 0.0, 1.0)) * (0.15 + 0.85 * light);
			sh = clamp(amount * (0.1 + 0.9 * light), 0.0, 0.96);
		}
		col = mix(rc, col, inside);
		al = mix(sh, al, inside);
	}
	// (a tiny dither: no colour bands in the soft gradients)
	float dn = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	ALBEDO = max(col + dn / 160.0, vec3(0.0));
	ALPHA = clamp(al, 0.0, 1.0);
}
"""

## Billowing clouds on a shell round the planet: thick white tops in the sun, grey bellies, a
## bright rim against the light; they melt into the haze at the horizon.
const CLOUDS := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 0.8);
uniform vec4 horizon_color : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform vec4 dusk_color : source_color = vec4(1.0, 0.45, 0.16, 1.0);
uniform float cover = 0.5;
uniform float speed = 0.01;
uniform float flash = 0.0;
uniform float gloom = 0.0;
uniform float shell_r = 300.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
global uniform vec4 sw_cloud;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float dens(vec3 d, float t) {
	vec3 q = d * 0.83 + vec3(t, t * 0.3, t * 0.7);
	float b = texture(noise3, q).r;
	float b2 = texture(noise3, q * 2.7 + 0.31).r;
	return b * 0.68 + b2 * 0.32;
}
void fragment() {
	vec3 o = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(wp - o);
	bool inside = length(o) < shell_r;
	if (inside == FRONT_FACING) { discard; }
	float b = dot(o, rd);
	float c = dot(o, o) - shell_r * shell_r;
	float h = b * b - c;
	if (h < 0.0) { discard; }
	h = sqrt(h);
	float t = inside ? (-b + h) : (-b - h);
	if (t < 0.0) { discard; }
	vec3 d = normalize(o + rd * t);
	float tm = sw_cloud.x;                 // (how far they have drifted: their shadows on the ground know it too)
	float n = dens(d, tm);
	float det = texture(noise3, d * 5.1 + tm * 2.0).g;
	float det2 = texture(noise3, d * 13.0 + tm * 3.0).g;
	float cv = cover * 0.82 + 0.06;
	float k = n - (1.0 - det) * 0.13 - (1.0 - det2) * 0.06;
	float a = smoothstep(cv, cv + 0.15, k);
	if (a < 0.004) { discard; }
	// light: less where the cloud is thicker towards the sun
	float toward = dens(normalize(d + sun_dir * 0.05), tm);
	float thick = clamp((k - cv) * 3.2, 0.0, 1.0);
	float shade = exp(-max(toward - cv, 0.0) * 4.0);
	float sm = dot(d, sun_dir);
	float day = smoothstep(-0.16, 0.2, sm);
	float warm = (1.0 - smoothstep(0.02, 0.42, sm)) * day;
	vec3 sunl = mix(vec3(1.0, 0.985, 0.95), dusk_color.rgb * 1.2, warm * 0.85);
	vec3 lit = color.rgb * sunl * (0.55 + 0.62 * shade);
	vec3 belly = color.rgb * mix(horizon_color.rgb, vec3(0.62, 0.68, 0.78), 0.55) * mix(0.75, 0.55, thick);
	vec3 cc = mix(belly, lit, clamp(shade * 1.25 - thick * 0.35 + det * 0.25, 0.0, 1.0));
	// the silver lining
	cc += sunl * pow(max(dot(rd, sun_dir), 0.0), 9.0) * (1.0 - thick) * 0.55;
	// at night the moon lights them from behind: dark bellies, silver edges
	cc = cc * day + color.rgb * mix(vec3(0.115, 0.14, 0.21), vec3(0.028, 0.035, 0.065), thick) * (1.0 - day);
	vec3 up = normalize(o);
	float mu = dot(rd, up);
	float haze = inside ? 1.0 - smoothstep(-0.12, 0.30, mu) : 0.0;
	cc = mix(cc, horizon_color.rgb * (0.05 + 0.95 * day) * mix(vec3(1.0), dusk_color.rgb * 1.3, warm * 0.6), haze * 0.75);
	cc = mix(cc, mix(vec3(dot(cc, vec3(0.3, 0.55, 0.15))), cc, 0.35) * mix(0.60, 0.34, thick), gloom * (inside ? 1.0 : 0.3));
	ALBEDO = cc + vec3(0.75, 0.75, 1.0) * flash * a;
	ALPHA = a * color.a * (1.0 - haze * 0.65);
}
"""


# ================================================================== the battlefield
## Flat ground from the same scanned soils: earth and stones, green (or whatever grows there)
## in patches; cover 0 = bare worn rock (the arena's floor)
const FLAT := """
shader_type spatial;
uniform sampler2D base_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D veg_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D veg_n : filter_linear_mipmap, repeat_enable;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform vec4 soil : source_color = vec4(0.4, 0.33, 0.25, 1.0);
uniform vec4 veg : source_color = vec4(0.25, 0.4, 0.12, 1.0);
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float cover = 0.8;
uniform float tile = 0.24;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = wp.xz;
	vec3 n1 = texture(noise3, vec3(q * 0.021, 0.3)).rgb;
	vec3 n2 = texture(noise3, vec3(q * 0.11, 0.7)).rgb;
	vec4 a = texture(base_a, q * tile);
	vec4 n = texture(base_n, q * tile);
	a.rgb = mix(a.rgb, vec3(0.42), cover < 0.01 ? 0.62 : 0.0);         // (the arena's floor stays quiet)
	vec3 c = soil.rgb * a.rgb * 2.381 * (0.55 + 0.45 * n.a) * (0.72 + 0.56 * (n1.b * 0.6 + n2.g * 0.4));
	vec4 va = texture(veg_a, q * tile * 1.7);
	vec4 vn = texture(veg_n, q * tile * 1.7);
	float k = smoothstep(1.0 - cover - 0.10, 1.0 - cover + 0.16, n1.r * 0.7 + n2.r * 0.3 + (a.a - 0.5) * 0.25) * step(0.01, cover);
	c = mix(c, veg.rgb * va.rgb * 2.0 * (0.55 + 0.45 * vn.a) * (0.75 + 0.5 * n2.b), k);
	vec4 nn = mix(n, vn, k);
	ALBEDO = c;
	ROUGHNESS = clamp(nn.b + 0.1, 0.35, 1.0);
	SPECULAR = 0.3;
	AO = nn.a;
	float bk = cover < 0.01 ? 0.45 : 0.9;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3((nn.x * 2.0 - 1.0) * bk, 1.0, (nn.y * 2.0 - 1.0) * bk)), 0.0)).xyz);
	EMISSION = glow.rgb * smoothstep(0.03, 0.0, abs(n2.b - 0.5)) * (0.7 + 0.3 * sin(TIME * 1.3 + n1.r * 20.0));
}
"""
static var _flat_sh: Shader = null


static func flat_ground(pid: String, soil: Color, veg: Color, cover: float, floor_only := false, glow := Color.BLACK) -> ShaderMaterial:
	if _flat_sh == null:
		_flat_sh = ShaderStore.of(FLAT)
	var g: Array = GROUND.get(pid, GROUND["pebble"])
	var m := ShaderMaterial.new()
	m.shader = _flat_sh
	var b := "cliff" if floor_only else str(g[0])
	for e: Array in [["base_a", tex(b + "_a")], ["base_n", tex(b + "_n")], ["veg_a", tex(str(g[1]) + "_a")], ["veg_n", tex(str(g[1]) + "_n")],
		["noise3", noise3()], ["soil", soil], ["veg", veg], ["cover", cover], ["tile", 0.16 if floor_only else 0.27], ["glow", glow]]:
		m.set_shader_parameter(str(e[0]), e[1])
	return m
