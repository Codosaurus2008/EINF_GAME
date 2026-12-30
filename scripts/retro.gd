class_name Retro
extends RefCounted
## (Dec 24) THE LOOK: research station, somewhere in the eighties, thirty years in service. Enamelled
## metal in off-white, grey, orange and red, chipped at the edges; bakelite, brass, chrome tubes;
## round instruments, square push buttons, lettering in two alphabets. And over everything the
## colours of old film: greens, blues and violets faded, reds and oranges still strong, black never
## quite black, white a little creamy.

# enamel and materials (sRGB)
const ENAMEL := Color("#cdc9bb")        # off-white housings
const GREY := Color("#a7a7a0")          # light grey panels
const STEEL := Color("#7f827e")         # mid grey
const IRON := Color("#4c4e4d")          # dark grey
const BAKELITE := Color("#262422")      # black plastic
const RED := Color("#a02e25")           # enamel red
const ORANGE := Color("#c65a28")        # signal orange
const SLATE := Color("#6b7d81")         # blue-grey instrument boxes
const BRASS := Color("#b18c4c")
const MUSTARD := Color("#a37f30")       # seat cloth
const KEY := Color("#c9bd9d")           # beige keys
const INK := Color("#2a2724")           # print on enamel
const LAMP := Color("#ffc27a")          # a warm bulb
const CRT := Color("#a9d9a4")           # phosphor

static var _lut: ImageTexture3D
static var _film: Shader


## One colour through the film
static func film_color(c: Color) -> Color:
	var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var h := c.h * 360.0
	# how much of its colour stays, and where the hue drifts: [hue, keeps, shift in degrees]
	const KEEP := [[0.0, 0.88, 4.0], [20.0, 0.88, 2.0], [32.0, 0.74, 0.0], [44.0, 0.60, -2.0], [60.0, 0.50, -5.0], [78.0, 0.43, -9.0], [98.0, 0.40, -14.0], [135.0, 0.38, -12.0], [170.0, 0.40, 8.0], [200.0, 0.46, 4.0], [228.0, 0.48, -8.0], [262.0, 0.42, -8.0], [292.0, 0.38, 14.0], [328.0, 0.54, 16.0], [360.0, 0.88, 4.0]]
	var keep := 1.0
	var shift := 0.0
	for i in KEEP.size() - 1:
		if h >= KEEP[i][0] and h <= KEEP[i + 1][0]:
			var k: float = (h - float(KEEP[i][0])) / (float(KEEP[i + 1][0]) - float(KEEP[i][0]))
			k = k * k * (3.0 - 2.0 * k)
			keep = lerpf(KEEP[i][1], KEEP[i + 1][1], k)
			shift = lerpf(KEEP[i][2], KEEP[i + 1][2], k)
			break
	var hsv := Color.from_hsv(fposmod(h + shift, 360.0) / 360.0, c.s, c.v)
	var hl := hsv.r * 0.299 + hsv.g * 0.587 + hsv.b * 0.114
	# (the brightness stays what it was)
	var o := Vector3(hsv.r, hsv.g, hsv.b) + Vector3.ONE * (l - hl)
	o = Vector3.ONE * l + (o - Vector3.ONE * l) * keep
	# the curve of the film: soft toe, soft shoulder, a little more contrast in the middle
	for i in 3:
		# (open shadows: nothing may drown in the dark)
		var x := pow(clampf(o[i], 0.0, 1.0), 0.90)
		var s := x * x * (3.0 - 2.0 * x)
		x = lerpf(x, s, 0.26)
		o[i] = 0.022 + x * 0.950
	# green-grey shadows, cream highlights
	var sh := 1.0 - smoothstep(0.0, 0.45, l)
	var hi := smoothstep(0.45, 1.0, l)
	o += Vector3(-0.004, 0.006, 0.002) * sh * smoothstep(0.0, 0.08, l + 0.03)
	o = o * Vector3.ONE.lerp(Vector3(1.012, 1.0, 0.945), hi)
	return Color(clampf(o.x, 0.0, 1.0), clampf(o.y, 0.0, 1.0), clampf(o.z, 0.0, 1.0))


## (all colours through the film as one strip of pictures: art/ui/film.png, made by tools/bake_lut.gd
## from film_color - counted anew here only if the file is missing)
const LUT_N := 24

static func lut_strip() -> Image:
	var im := Image.create(LUT_N * LUT_N, LUT_N, false, Image.FORMAT_RGB8)
	var m := LUT_N - 1.0
	for b in LUT_N:
		for g in LUT_N:
			for r in LUT_N:
				im.set_pixel(b * LUT_N + r, g, film_color(Color(r / m, g / m, b / m)))
	return im


static func lut() -> ImageTexture3D:
	if _lut == null:
		var strip: Image = null
		if ResourceLoader.exists("res://art/ui/film.png"):
			var tx := load("res://art/ui/film.png") as Texture2D
			if tx != null:
				strip = tx.get_image()
		if strip == null or strip.get_width() != LUT_N * LUT_N:
			strip = lut_strip()
		if strip.is_compressed():
			strip.decompress()
		strip.convert(Image.FORMAT_RGB8)
		var ims: Array[Image] = []
		for b in LUT_N:
			ims.append(strip.get_region(Rect2i(b * LUT_N, 0, LUT_N, LUT_N)))
		_lut = ImageTexture3D.new()
		_lut.create(Image.FORMAT_RGB8, LUT_N, LUT_N, LUT_N, false, ims)
	return _lut


## The film for a 3D picture (costs nothing extra: it is part of the last step of the renderer)
static func grade(env: Environment) -> void:
	env.adjustment_enabled = true
	env.adjustment_color_correction = lut()


## The film for a flat page (map, lab ...): colours, a breath of grain, darker corners
static func film(parent: Node) -> ColorRect:
	if _film == null:
		_film = Shader.new()
		_film.code = "shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scr : hint_screen_texture, filter_nearest;
uniform sampler3D lut : filter_linear;
float h(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	vec3 c = texture(scr, SCREEN_UV).rgb;
	c = texture(lut, c * (23.0 / 24.0) + 0.5 / 24.0).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	float t = floor(TIME * 18.0);
	float g = h(floor(FRAGCOORD.xy * 0.75) + vec2(t * 17.0, t * 31.0)) - 0.5;
	c += g * 0.045 * (0.35 + 0.65 * (1.0 - abs(l * 2.0 - 1.0)));
	vec2 v = SCREEN_UV - 0.5;
	c *= 1.0 - smoothstep(0.30, 0.95, dot(v, v) * 2.0) * 0.34;
	COLOR = vec4(c, 1.0);
}
"
	var r := ColorRect.new()
	r.name = "Film"
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _film
	m.set_shader_parameter("lut", lut())
	r.material = m
	parent.add_child(r)
	return r


# ================================================================== a poster
## A printed poster of the eighties, once folded, a little faded: broad rays around a middle, a red
## band for the title. k = how far it has come out of the dark (grows from the middle)
const POSTER := "shader_type canvas_item;
uniform sampler2D wear_t : repeat_enable, filter_linear;
uniform vec2 mid = vec2(330.0, 420.0);
uniform vec4 ray_a : source_color = vec4(0.66, 0.25, 0.16, 1.0);
uniform vec4 ray_b : source_color = vec4(0.84, 0.77, 0.61, 1.0);
uniform vec4 band : source_color = vec4(0.52, 0.16, 0.12, 1.0);
uniform vec2 band_y = vec2(30.0, 176.0);
uniform float k = 1.0;
void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0);
	vec2 d = p - mid; float r = length(d);
	float a = atan(d.y, d.x) / 6.28318 * 28.0 + TIME * 0.03;
	float w = r * 6.28318 / 28.0;
	float ed = (0.5 - abs(fract(a) - 0.5)) * w * 0.5;
	float aa = fwidth(p.x) * 0.8;
	float s = smoothstep(-aa, aa, (fract(a * 0.5) < 0.5 ? 1.0 : -1.0) * (abs(fract(a) - 0.5) < 0.5 ? ed : -ed));
	vec3 c = mix(ray_a.rgb, ray_b.rgb, s);
	// rings around the planet
	float ring = min(abs(r - 246.0), abs(r - 262.0));
	c = mix(c, r < 246.0 ? ray_b.rgb * 0.94 : c, step(r, 246.0));
	c = mix(c, band.rgb, smoothstep(1.0 + aa, 1.0, abs(r - 254.0) - 5.0));
	// the band of the title
	float by = smoothstep(-aa, aa, min(p.y - band_y.x, band_y.y - p.y));
	c = mix(c, band.rgb, by);
	float ln = min(abs(p.y - band_y.x - 7.0), abs(p.y - band_y.y + 7.0));
	c = mix(c, ray_b.rgb, smoothstep(1.4 + aa, 1.4, ln));
	// print: coarse dots, ink that did not take everywhere
	vec3 t = texture(wear_t, p / 420.0).rgb; vec3 t2 = texture(wear_t, p.yx / 170.0 + 0.3).rgb;
	vec2 g = mat2(vec2(0.88, 0.48), vec2(-0.48, 0.88)) * p / 3.6; float dot_ = length(fract(g) - 0.5);
	c *= 0.955 + 0.07 * smoothstep(0.30, 0.42, dot_);
	c = mix(c, vec3(0.80, 0.745, 0.60), smoothstep(0.86, 0.95, t.g * 0.55 + t2.g * 0.45) * 0.75);
	c *= 0.90 + 0.14 * t.r; c = mix(c, c * 1.18, t.b * 0.35);
	// it was folded once: two creases down, one across
	for (int i = 0; i < 3; i++) {
		float x = i == 0 ? p.x - 426.0 : (i == 1 ? p.x - 853.0 : p.y - 372.0);
		c *= 1.0 - 0.16 * exp(-abs(x) / 9.0) * step(x, 0.0) + 0.10 * exp(-abs(x) / 7.0) * step(0.0, x);
		c = mix(c, vec3(0.86, 0.81, 0.68), smoothstep(1.6, 0.4, abs(x + (t2.r - 0.5) * 1.4)) * smoothstep(0.35, 0.8, t2.g) * 0.8);
	}
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	float al = smoothstep(0.0, 1.0, clamp(k * 1500.0 - r, 0.0, 260.0) / 260.0);
	COLOR = vec4(c * 0.92, al * COLOR.a);
}
"
static var _poster: Shader


static func poster(parent: Control, mid: Vector2, band_y := Vector2(30, 176)) -> ColorRect:
	if _poster == null:
		_poster = ShaderStore.of(POSTER)
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _poster
	m.set_shader_parameter("wear_t", load("res://art/ui/wear.png"))
	m.set_shader_parameter("mid", mid)
	m.set_shader_parameter("band_y", band_y)
	r.material = m
	parent.add_child(r)
	return r


# ================================================================== worn plates for the interface
## Everything flat is made of the same few things as the spacecraft: an enamelled plate, a dark
## key, an instrument panel with screws, a cream key cap. One material draws them all, sharp at
## every size (the size comes from the picture itself), each piece with its own scratches.
const ENAMELLED := 0       # COLOR = the paint
const DARK_KEY := 1        # COLOR = the light on its left edge
const PANEL := 2           # COLOR = the tab at the top, alpha = how solid
const CARD := 3            # COLOR = its frame when chosen (state 1)
const PAPER := 4           # an index card; COLOR = its printed frame; state 1 chosen, 2 lit, 3 empty

const PLATE := "shader_type canvas_item;
uniform sampler2D wear_t : repeat_enable, filter_linear;
float h1(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	vec2 fw = max(fwidth(UV), vec2(1e-6));
	vec2 cell = floor(UV);
	vec2 uv = UV - cell;
	float k = 1.0 / (SCREEN_PIXEL_SIZE.y * 720.0);
	vec2 s = 1.0 / fw / k;
	vec2 p = uv * s;
	float kd = floor(cell.y / 4.0 + 0.01);
	float st = cell.y - kd * 4.0;
	vec4 tint = COLOR;
	if (kd > 1.5 && kd < 2.5) { p -= 14.0; s -= 28.0; }
	float rad = 4.0;
	vec2 q = abs(p - s * 0.5) - s * 0.5 + rad;
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rad;
	vec2 n = (q.x > 0.0 && q.y > 0.0) ? normalize(q) : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
	n *= sign(p - s * 0.5);
	float cover = clamp(0.5 - d * k, 0.0, 1.0);
	vec2 o = vec2(h1(cell.x), h1(cell.x + 7.3)) * 400.0;
	vec3 w = texture(wear_t, (p + o) / 380.0).rgb;
	vec3 w2 = texture(wear_t, (p.yx * 2.1 + o.yx) / 380.0).rgb;
	float gr = h2(floor(FRAGCOORD.xy)) - 0.5;
	float cv = w.g * 0.60 + w2.g * 0.40;
	float e = smoothstep(-7.0, -0.4, d);
	vec3 c; float a = 1.0;
	if (kd < 0.5) {
		// ENAMEL
		c = tint.rgb * (1.07 - 0.17 * uv.y);
		c = mix(c, c * vec3(0.66, 0.60, 0.52), smoothstep(0.50, 1.0, w.r) * 0.62);
		c *= 1.0 - n.y * smoothstep(-2.6, -0.8, d) * (st > 1.5 && st < 2.5 ? -0.30 : 0.30);
		c = mix(c, c * 1.30 + 0.035, w.b * 0.34);
		c *= 1.0 + gr * 0.05;
		float chip = smoothstep(0.0, 0.035, cv + e * 0.40 - 1.00);
		float bare = smoothstep(0.0, 0.035, cv + e * 0.40 - 1.08);
		c = mix(c, vec3(0.125, 0.098, 0.080), chip * 0.88);
		c = mix(c, vec3(0.47, 0.455, 0.43) * (0.75 + 0.5 * w2.r), bare * 0.92);
		c *= 1.0 - 0.55 * smoothstep(-1.0, -0.2, d);
		if (st > 0.5 && st < 1.5) { c = c * 1.16 + 0.03; }
		if (st > 1.5 && st < 2.5) { c *= 0.84; }
		if (st > 2.5) { c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.25) * 0.42; }
		a = tint.a;
	} else if (kd < 1.5) {
		// a key of dark steel, its own colour only in the lamp on the left
		vec3 base = vec3(0.180, 0.170, 0.156);
		if (st > 0.5 && st < 1.5) { base = mix(base * 1.5, tint.rgb * 0.62, 0.55); }
		if (st > 1.5 && st < 2.5) { base = tint.rgb * 0.45; }
		c = base * (1.10 - 0.24 * uv.y) * (0.90 + 0.22 * w.r);
		c *= 1.0 - n.y * smoothstep(-2.2, -0.7, d) * (st > 1.5 && st < 2.5 ? -0.34 : 0.34);
		c += w.b * 0.045 + gr * 0.012;
		float bare = smoothstep(0.0, 0.05, cv + e * 0.42 - 1.05);
		c = mix(c, vec3(0.44, 0.425, 0.40), bare * 0.80);
		c *= 1.0 - 0.5 * smoothstep(-1.0, -0.2, d);
		float lamp = step(4.0, p.x) * step(p.x, 7.0) * step(6.0, p.y) * step(p.y, s.y - 6.0);
		c = mix(c, tint.rgb * (st > 2.5 ? 0.35 : 1.0), lamp * 0.95);
		if (st > 2.5) { c *= 0.62; a = 0.75; }
		a *= tint.a;
	} else if (kd < 2.5) {
		// INSTRUMENT PANEL: soot-black paint in a worn frame, held by four screws
		c = vec3(0.108, 0.101, 0.092) * (0.84 + 0.34 * w.r) + gr * 0.010 + w.b * 0.016;
		c *= 1.0 + 0.20 * smoothstep(90.0, 0.0, p.y);
		float line = smoothstep(-1.9, -1.2, d);
		c = mix(c, vec3(0.42, 0.40, 0.36) * (0.45 + 0.75 * cv), line);
		c = mix(c, vec3(0.030, 0.028, 0.026), smoothstep(-5.5, -1.9, d) * (1.0 - line) * 0.55);
		vec2 sq = min(p, s - p) - 9.0;
		float sr = length(sq);
		if (s.x > 120.0 && s.y > 60.0) {
			float an = h1(cell.x + floor(p.x / s.x + 0.5) * 3.0 + floor(p.y / s.y + 0.5) * 5.0) * 3.14;
			vec3 sc = vec3(0.36, 0.345, 0.32) * (1.0 - 0.10 * sq.y);
			sc *= 1.0 - 0.75 * smoothstep(1.1, 0.4, abs(dot(sq, vec2(cos(an), sin(an)))));
			c = mix(c, vec3(0.02), smoothstep(4.6, 3.6, sr) * 0.7);
			c = mix(c, sc, smoothstep(3.6, 2.9, sr));
		}
		float tw = min(52.0, s.x * 0.3);
		float tab = step(20.0, p.x) * step(p.x, 20.0 + tw) * step(p.y, 4.0) * step(0.0, p.y);
		c = mix(c, tint.rgb * (0.78 + 0.3 * w.r), tab * step(0.02, dot(tint.rgb, vec3(1.0))) * (1.0 - 0.8 * smoothstep(0.62, 0.70, cv)));
		a = tint.a;
		// the shadow behind it
		vec2 q2 = abs(p - vec2(0.0, 4.0) - s * 0.5) - s * 0.5 + 10.0;
		float d2 = length(max(q2, vec2(0.0))) + min(max(q2.x, q2.y), 0.0) - 10.0;
		float sh = pow(clamp(1.0 - (d2 + 5.0) / 15.0, 0.0, 1.0), 2.0) * 0.5 * tint.a;
		c = mix(vec3(0.0), c, cover);
		a = mix(sh, a, cover);
		cover = 1.0;
	} else if (kd > 3.5) {
		// an index card of thick paper, yellow by now, with a printed frame
		c = vec3(0.795, 0.745, 0.615) * (0.93 + 0.12 * w.r) * (1.02 - 0.05 * uv.y);
		c = mix(c, vec3(0.60, 0.47, 0.30), smoothstep(0.80, 1.0, cv) * 0.35);
		c *= 1.0 - 0.16 * smoothstep(-16.0, 0.0, d);
		c += gr * 0.020 - w.b * 0.05;
		float in0 = abs(d + 5.0);
		float wide = st > 0.5 && st < 1.5 ? 1.5 : 0.55;
		float ln = smoothstep(wide + 0.6, wide - 0.1, in0) * (0.55 + 0.45 * smoothstep(0.30, 0.55, w2.g));
		c = mix(c, tint.rgb, ln * (st > 0.5 && st < 1.5 ? 1.0 : 0.75));
		if (st > 1.5 && st < 2.5) { c *= 1.09; }
		if (st > 2.5) { c = mix(c, vec3(dot(c, vec3(0.333))), 0.5) * 0.36; }
		c *= 1.0 - 0.45 * smoothstep(-1.0, -0.2, d);
		a = tint.a;
	} else {
		// a card in a list
		c = vec3(0.150, 0.142, 0.130) * (0.86 + 0.28 * w.r) + w.b * 0.02 + gr * 0.010;
		if (st > 0.5 && st < 1.5) { c *= 1.40; }
		float line = smoothstep(st > 0.5 && st < 1.5 ? -2.6 : -1.6, -0.9, d);
		c = mix(c, st > 0.5 && st < 1.5 ? tint.rgb : vec3(0.30, 0.285, 0.26), line * (0.55 + 0.45 * cv));
		a = 0.92 * tint.a;
	}
	COLOR = vec4(clamp(c, vec3(0.0), vec3(1.0)), a * cover);
}
"

static var _plate_m: ShaderMaterial
static var _white: ImageTexture
static var _count := 0


static func plate_mat() -> ShaderMaterial:
	if _plate_m == null:
		var sh := ShaderStore.of(PLATE)
		_plate_m = ShaderMaterial.new()
		_plate_m.shader = sh
		_plate_m.set_shader_parameter("wear_t", load("res://art/ui/wear.png"))
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		im.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(im)
	return _plate_m


## One plate behind a control (it is not a child, so containers and texts do not notice it)
class Plate:
	extends RefCounted
	var rid: RID
	var no := 0

	func _init(c: CanvasItem) -> void:
		var m := Retro.plate_mat()
		rid = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(rid, c.get_canvas_item())
		RenderingServer.canvas_item_set_draw_behind_parent(rid, true)
		RenderingServer.canvas_item_set_material(rid, m.get_rid())
		Retro._count += 1
		no = Retro._count % 61

	func clear() -> void:
		RenderingServer.canvas_item_clear(rid)

	func paint(r: Rect2, kind: int, state: int, col: Color) -> void:
		var rr := r.grow(14.0) if kind == Retro.PANEL else r
		RenderingServer.canvas_item_add_texture_rect_region(rid, rr, Retro._white.get_rid(), Rect2(Vector2(no, kind * 4 + state) * 4.0, Vector2(4, 4)), col, false, false)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and rid.is_valid():
			RenderingServer.free_rid(rid)


## A plate behind `c` that follows its size; look() gives [kind, state, colour] each time it is drawn
static func back(c: Control, look: Callable) -> void:
	var pl := Plate.new(c)
	c.draw.connect(func() -> void:
		pl.clear()
		var q: Array = look.call()
		if not q.is_empty():
			pl.paint(Rect2(Vector2.ZERO, c.size), int(q[0]), int(q[1]), q[2]))
