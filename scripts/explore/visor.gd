class_name HelmetVisor
extends ColorRect
## (Dec 24) You look out through a helmet: a soft dark rim in the corners, glare and fine scratches
## when you look towards the sun, rain that runs down the glass, frost that grows in from the
## edges in a blizzard, your breath on the inside when it is cold, cracks after a hard hit (the
## glass heals itself), dust, ash, spores - and now and then a fruit.
## Lies behind the interface, only in first person. The parts that are not needed cost nothing.

const SHADER := "shader_type canvas_item;
render_mode unshaded;
//<
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
//>
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float aspect = 1.6;
uniform float rain = 0.0;
uniform float frost = 0.0;
uniform float breath = 0.0;
uniform float crack = 0.0;
uniform vec2 crack_at = vec2(0.6, 0.35);
uniform vec3 sun = vec3(0.5, 0.5, 0.0);
uniform vec4 sun_c : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform vec4 splat = vec4(0.5, 0.5, 0.0, 0.0);
uniform vec4 splat_c : source_color = vec4(0.8, 0.25, 0.1, 1.0);
uniform vec4 dust : source_color = vec4(0.6, 0.5, 0.4, 0.0);
uniform float day = 1.0;
uniform float rim_k = 1.0;
uniform float danger = 0.0;
float n2(vec2 p) { return texture(noise_tex, p).r; }
vec3 h3(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }
// water on the glass: xy = how much it bends the picture, z = how wet
vec3 drops(vec2 uv, float t, float k) {
	vec3 o = vec3(0.0);
	for (int l = 0; l < 2; l++) {
		float n = l == 0 ? 13.0 : 23.0;
		vec2 g = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * uv * vec2(aspect, 1.0) * n;
		g.y += h3(vec2(floor(g.x), float(l) * 9.0 + 2.0)).x;
		vec2 id = floor(g); vec2 f = fract(g) - 0.5;
		vec3 h = h3(id + float(l) * 71.0);
		if (h.z > k * 0.8) { continue; }
		float life = fract(h.x * 7.0 + t * (0.10 + h.y * 0.12));
		float r = (0.12 + 0.24 * h.y) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.7, 1.0, life));
		vec2 c = (h.xy - 0.5) * (0.9 - 2.0 * r);
		vec2 d = f - c;
		float m = smoothstep(r, r * 0.55, length(d));
		d = vec2(d.x * 0.94 - d.y * 0.34, d.x * 0.34 + d.y * 0.94);
		o += vec3(d / max(r, 0.01) * m, m);
	}
	// big ones run down and leave a wet trail
	vec2 g = uv * vec2(aspect * 7.0, 1.6);
	float col = floor(g.x);
	vec3 hc = h3(vec2(col, 5.0));
	g.y -= t * (0.10 + 0.16 * hc.x) + hc.y * 9.0;
	float row = floor(g.y);
	vec3 h = h3(vec2(col, row));
	if (h.z < k * 0.75) {
		vec2 f = fract(g) - 0.5;
		float wig = (n2(vec2(col * 0.13, uv.y * 0.35)) - 0.5) * 0.5;
		float x = f.x - wig;
		float y0 = 0.28 + 0.06 * sin(t * 2.0 + h.x * 40.0);
		vec2 d = vec2(x, (f.y - y0) * 7.0 / 1.6 / aspect * 1.6);
		float r = 0.13 + 0.07 * h.y;
		float m = smoothstep(r, r * 0.5, length(d));
		o += vec3(d / r * m, m);
		float tr = smoothstep(0.07, 0.02, abs(x)) * step(f.y, y0) * smoothstep(-0.5, 0.2, f.y);
		tr *= 0.5 + 0.5 * step(0.45, fract(f.y * 9.0 + h.x * 3.0));
		o += vec3(x / 0.07 * tr * 0.6, 0.0, tr * 0.6);
	}
	return o;
}
void fragment() {
	vec2 uv = UV;
	vec2 p = (uv - 0.5) * 2.0;
	vec4 c = vec4(0.0);
	float d = pow(abs(p.x) / 1.09, 6.0) + pow(abs(p.y) / 1.09, 5.0);
//<
	if (rain > 0.01) {
		vec3 w = drops(uv, TIME, rain);
		float wet = clamp(w.z, 0.0, 1.0);
		if (wet > 0.003) {
			vec3 bg = texture(screen_tex, SCREEN_UV - w.xy * vec2(0.022, 0.032)).rgb;
			float edge = clamp(length(w.xy), 0.0, 1.4);
			bg *= 1.0 - 0.28 * edge * edge;
			bg += vec3(0.30, 0.33, 0.36) * smoothstep(0.45, 0.9, dot(w.xy, vec2(-0.5, -0.75))) * wet * mix(0.25, 1.0, day);
			c = vec4(bg, wet);
		}
	}
//>
	if (dust.a > 0.01) {
		float n = n2(uv * vec2(aspect, 1.0) * 1.7) * 0.6 + n2(uv * vec2(aspect, 1.0) * 6.0 + 0.3) * 0.4;
		float a = smoothstep(0.62 - dust.a * 0.10, 0.86, n * 0.8 + smoothstep(0.1, 1.0, d) * 0.34) * dust.a * 0.42;
		c = mix(c, vec4(dust.rgb * mix(0.25, 1.0, day), 1.0), a);
	}
	if (frost > 0.01) {
		// ferns of ice from the rim inwards
		vec2 q = uv * vec2(aspect, 1.0);
		float a = n2(q * 1.1); float b = n2(q * 3.7 + a * 0.35); float e = n2(q * 11.0 + b * 0.2);
		float fern = abs(b - 0.5) * 2.0;
		float edge = d * 0.95 + (a - 0.5) * 0.55 + frost * 0.95;
		float m = smoothstep(1.0, 1.5, edge);
		float ice = m * (0.35 + 0.65 * smoothstep(0.25, 0.0, fern)) * (0.7 + 0.5 * e);
		c = mix(c, vec4(vec3(0.80, 0.90, 1.0) * mix(0.18, 1.0, day), 1.0), clamp(ice, 0.0, 0.92));
	}
	if (breath > 0.01) {
		float m = smoothstep(1.0, 0.1, length((p - vec2(0.0, 0.95)) / vec2(0.75, 0.85)));
		float n = 0.6 + 0.8 * n2(uv * vec2(aspect, 1.0) * 0.8 + vec2(0.0, TIME * 0.01));
		c = mix(c, vec4(vec3(0.86, 0.92, 0.98) * mix(0.22, 0.95, day), 1.0), clamp(m * n * breath, 0.0, 0.6));
	}
	if (sun.z > 0.01) {
		vec2 s = (uv - sun.xy) * vec2(aspect, 1.0);
		float r = length(s);
		float an = atan(s.y, s.x);
		// hair-fine scratches light up in circles round the sun
		float sc = pow(n2(vec2(an * 0.9, r * 2.2)), 5.0) * 1.6 + pow(n2(vec2(an * 3.1 + 0.4, r * 0.5)), 6.0) * 1.2;
		float veil = exp(-r * 3.6) * 0.20 + sc * exp(-r * 4.6) * 0.42;
		vec3 g = sun_c.rgb * veil;
		// ghosts between the two sheets of glass
		vec2 ax = (vec2(0.5) - sun.xy);
		for (int i = 0; i < 3; i++) {
			float k = i == 0 ? 1.35 : (i == 1 ? 1.75 : 2.25);
			float rr = i == 0 ? 0.035 : (i == 1 ? 0.075 : 0.13);
			vec2 gp = (uv - (sun.xy + ax * k)) * vec2(aspect, 1.0);
			float l = length(gp);
			g += (i == 1 ? vec3(0.35, 0.75, 0.6) : vec3(0.9, 0.55, 0.3)) * smoothstep(rr, rr * 0.92, l) * (0.35 + 0.65 * smoothstep(rr * 0.6, rr, l)) * 0.045;
		}
		g *= sun.z;
		c.rgb = c.rgb * c.a + g; float na = clamp(c.a + max(g.r, max(g.g, g.b)), 0.0, 1.0); c = vec4(na > 0.001 ? c.rgb / na : vec3(0.0), na);
	}
	if (crack > 0.01) {
		vec2 s = (uv - crack_at) * vec2(aspect, 1.0);
		float r = length(s); float an = atan(s.y, s.x) / 6.2832 + 0.5;
		float cr = 0.0;
		for (int i = 0; i < 2; i++) {
			float n = i == 0 ? 11.0 : 17.0;
			// (glass breaks in straight pieces)
			float sr = r * 11.0 + h3(vec2(floor(an * n), 8.0)).y; float sa = floor(an * n) * 3.1 + float(i) * 17.0;
			float w = (mix(h3(vec2(floor(sr), sa)).x, h3(vec2(floor(sr) + 1.0, sa)).x, fract(sr)) - 0.5) * 0.55;
			float x = fract(an * n + w) - 0.5;
			float len = (i == 0 ? 0.42 : 0.20) * (0.35 + 0.9 * h3(vec2(floor(an * n), float(i) + 4.0)).z) * (0.4 + h3(vec2(floor(an * n + w), 3.0)).x) * crack;
			cr = max(cr, smoothstep(0.0030, 0.0006, abs(x) / n * 6.2832 * r) * step(r, len));
		}
		float ring = smoothstep(0.004, 0.001, abs(r - 0.05 - 0.012 * n2(vec2(an * 2.0, 0.2)))) * step(0.35, n2(vec2(an * 5.0, 0.7)));
		cr = max(cr, ring);
		c = mix(c, vec4(vec3(0.92, 0.96, 1.0), 1.0), cr * 0.55 * smoothstep(0.0, 0.25, crack));
	}
	if (splat.z > 0.01) {
		vec2 s = (uv - splat.xy) * vec2(aspect, 1.0);
		s.y -= max(0.0, s.y) * splat.w * 0.55;
		float r = length(s); float an = atan(s.y, s.x);
		float bl = 0.13 + 0.09 * n2(vec2(an * 0.55, 0.3)) + 0.10 * pow(n2(vec2(an * 1.4, 0.8)), 3.0);
		float m = smoothstep(bl, bl * 0.9, r);
		float dr = 0.0;
		for (int i = 0; i < 3; i++) { float x = s.x - (float(i) - 1.0) * 0.055 - 0.01; dr = max(dr, smoothstep(0.012, 0.006, abs(x)) * step(0.0, s.y) * step(s.y, 0.12 + splat.w * (0.22 + 0.13 * float(i % 2)))); }
		m = max(m, dr);
		float th = n2(uv * 5.0);
		c = mix(c, vec4(splat_c.rgb * (0.55 + 0.7 * th) * mix(0.4, 1.0, day) + vec3(0.25) * smoothstep(0.75, 0.9, th), 1.0), m * splat.z * 0.93);
	}
	// the rim: a rubber seal and the shell of the helmet
	float rk = smoothstep(0.80, 1.18, d) * rim_k;
	float seal = smoothstep(1.02, 1.10, d) * (1.0 - smoothstep(1.16, 1.26, d));
	vec3 shell = mix(vec3(0.012, 0.014, 0.018), vec3(0.05, 0.055, 0.065) * (0.25 + 0.75 * day), seal);
	shell += vec3(0.02, 0.10, 0.12) * smoothstep(0.55, 1.0, p.y) * smoothstep(1.0, 1.1, d) * 0.7;
	c = mix(c, vec4(shell, 1.0), clamp(rk * rk * 0.55 + smoothstep(1.02, 1.12, d) * 0.92 * rim_k, 0.0, 0.97));
	if (danger > 0.01) {
		float v = smoothstep(0.35, 1.25, d) * danger * (0.75 + 0.25 * sin(TIME * 6.0));
		c = mix(c, vec4(0.55, 0.02, 0.0, 1.0), v * 0.6);
	}
	COLOR = c;
}
"

var es: ExploreScreen
var mat: ShaderMaterial
var wet_sh: Shader
var dry_sh: Shader
var frost := 0.0
var breath := 0.0
var crack := 0.0
var splat := 0.0
var splat_age := 0.0
var rain := 0.0
var dust := 0.0
var sun_k := 0.0
var tired := 0.0
var _breath_t := 0.0
var snd_breath: AudioStreamPlayer
var snd_heart: AudioStreamPlayer


func setup(s: ExploreScreen) -> void:
	es = s
	name = "Visor"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	# (Dec 27: without rain the glass bends nothing. Then a version without the picture behind it does: for that
	# the whole screen was copied once more in every picture)
	var parts := SHADER.split("//<")
	wet_sh = ShaderStore.of(SHADER)
	dry_sh = ShaderStore.of(parts[0] + parts[1].get_slice("//>", 1) + parts[2].get_slice("//>", 1))
	mat = ShaderMaterial.new()
	mat.shader = dry_sh
	# (both are made now, not when the first drop falls)
	var tiny := ColorRect.new()
	tiny.size = Vector2.ONE
	tiny.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tm := ShaderMaterial.new()
	tm.shader = wet_sh
	tiny.material = tm
	add_child(tiny)
	get_tree().create_timer(2.0, false).timeout.connect(tiny.queue_free)
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.02
	n.fractal_octaves = 4
	mat.set_shader_parameter("noise_tex", ImageTexture.create_from_image(n.get_seamless_image(256, 256)))
	material = mat
	snd_breath = _loop("breath")
	snd_heart = _loop("heart")


func _loop(f: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = es._load_loop("res://audio/ambient/%s.wav" % f)
	a.volume_db = -60.0
	add_child(a)
	return a


## A hard hit: the glass cracks where it came from and heals again
func hit(k: float, from_right: float) -> void:
	crack = clampf(maxf(crack, k), 0.35, 1.0)
	mat.set_shader_parameter("crack_at", Vector2(0.5 + clampf(from_right, -1.0, 1.0) * 0.3 + randf_range(-0.06, 0.06), randf_range(0.22, 0.45)))
	es.world.play_sfx("visorcrack", clampf(k, 0.3, 0.8))


func fruit(col: Color) -> void:
	splat = 1.0
	splat_age = 0.0
	mat.set_shader_parameter("splat_c", col)
	mat.set_shader_parameter("splat", Vector4(randf_range(0.36, 0.64), randf_range(0.3, 0.5), 1.0, 0.0))


func update(delta: float) -> void:
	var w := es.world
	var ex := es.explorer
	visible = es.view_k > 0.9 and not es.inside_view() and es.mode == "foot" and not es.cine_on
	var hp_low := 1.0 - smoothstep(12.0, 42.0, es.hp)
	var run := clampf((ex.speed() - 4.4) / 1.4, 0.0, 1.0) if es.mode == "foot" and es.riding == null else 0.0
	tired = move_toward(tired, run, delta * (0.09 if run > tired else 0.14))
	_sound(snd_breath, maxf(tired * 0.8, hp_low), -30.0, -9.0, 0.95 + tired * 0.55)
	_sound(snd_heart, hp_low, -34.0, -5.0, 1.0 + hp_low * 0.5)
	if not visible:
		return
	var sz := get_viewport_rect().size
	mat.set_shader_parameter("aspect", sz.x / maxf(sz.y, 1.0))
	var indoors: bool = es.inside_view()
	var day: float = clampf(w.daylight, 0.06, 1.0)
	mat.set_shader_parameter("day", day)
	var wt := w.weather
	var u := ex.up()
	var under := w.underwater > 0.0
	# rain (only when you are out in it)
	var r_want := clampf(float(wt.rain) * 1.1, 0.0, 1.0) if wt != null and not under and not indoors else 0.0
	rain = move_toward(rain, r_want, delta * (0.5 if r_want > rain else 0.12))
	mat.set_shader_parameter("rain", rain)
	var want_sh := wet_sh if rain > 0.01 else dry_sh
	if mat.shader != want_sh:
		mat.shader = want_sh
	# cold: frost at the rim, breath on the glass
	var cold := 1.0 if w.pid == "glacia" else 0.0
	var storm: float = es.storm_k() if cold > 0.0 else 0.0
	var f_want := cold * (0.16 + 0.5 * storm) if not indoors else 0.0
	frost = move_toward(frost, f_want, delta * 0.07)
	mat.set_shader_parameter("frost", frost)
	_breath_t += delta * (1.0 + tired * 1.4)
	var puff := pow(maxf(0.0, sin(_breath_t * 1.7)), 3.0)
	breath = lerpf(breath, puff * (0.34 * cold + 0.20 * tired + 0.10 * rain), minf(1.0, delta * 3.0))
	mat.set_shader_parameter("breath", breath)
	# dust, ash, spores in a storm
	var dcol: Color = {"ferrum": Color("#3a2c26"), "pebble": Color("#8a8076"), "solara": Color("#d8b070"), "mycelia": Color("#b06ad8")}.get(w.pid, Color("#8a7a66"))
	var d_want := 0.0 if cold > 0.0 or indoors or w.pid in ["aquora", "verdis"] else es.storm_k() * 0.8
	dust = move_toward(dust, d_want, delta * 0.12)
	mat.set_shader_parameter("dust", Color(dcol, dust))
	crack = move_toward(crack, 0.0, delta * 0.14)
	mat.set_shader_parameter("crack", crack)
	if splat > 0.0:
		splat_age += delta
		splat = 1.0 - smoothstep(2.6, 4.2, splat_age)
		var sv: Vector4 = mat.get_shader_parameter("splat")
		mat.set_shader_parameter("splat", Vector4(sv.x, sv.y, splat, smoothstep(0.1, 3.5, splat_age)))
	mat.set_shader_parameter("danger", hp_low)
	# the sun in the glass
	var sd := w.sun_dir
	var want := 0.0
	var cam := es.cam
	var ld := -cam.global_basis.z
	if not under and not indoors and ld.dot(sd) > 0.45 and sd.dot(u) > -0.05:
		var p := cam.unproject_position(cam.global_position + sd * 100.0) / sz
		var out := maxf(absf(p.x - 0.5), absf(p.y - 0.5))
		want = (1.0 - smoothstep(0.45, 0.85, out)) * smoothstep(-0.05, 0.08, sd.dot(u)) * clampf(1.0 - float(wt.dark) * 1.2, 0.0, 1.0)
		if int(es.t * 8.0) != int((es.t - delta) * 8.0):
			_shade = 1.0 if w.ray_free(cam.global_position, sd, 60.0) else 0.0
		want *= _shade
		mat.set_shader_parameter("sun_c", w.sun.light_color)
		sun_k = lerpf(sun_k, want, minf(1.0, delta * 7.0))
		mat.set_shader_parameter("sun", Vector3(p.x, p.y, sun_k))
	elif sun_k > 0.0:
		sun_k = 0.0
		mat.set_shader_parameter("sun", Vector3(0.5, 0.5, 0.0))


var _shade := 1.0


func _sound(a: AudioStreamPlayer, k: float, quiet: float, loud: float, pitch: float) -> void:
	if a.stream == null:
		return
	if k < 0.05:
		if a.playing:
			a.stop()
		return
	if not a.playing:
		a.play()
	a.volume_db = lerpf(quiet, loud, clampf(k, 0.0, 1.0))
	a.pitch_scale = pitch
