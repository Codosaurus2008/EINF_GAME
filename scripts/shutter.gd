class_name Shutter
extends CanvasLayer
## (Dec 25) Between two pages the steel doors of the ship close, the next page is set up behind them,
## and they open again: what takes a moment to build is never seen as a frozen picture.

const PLATES := "shader_type canvas_item;
uniform sampler2D wear_t : repeat_enable, filter_linear;
uniform float k = 0.0;             // 0 open .. 1 closed
uniform float turn = 0.0;          // the wheel in the middle
void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0);
	float side = p.x < 640.0 ? -1.0 : 1.0;
	float gap = (1.0 - k) * 700.0;
	vec2 q = vec2(p.x - side * gap, p.y);             // a point on the plate itself
	bool on = side < 0.0 ? q.x < 640.0 - gap * 0.0 && p.x < 640.0 - gap : p.x > 640.0 + gap;
	if (!on) { discard; }
	vec3 w = texture(wear_t, q / 520.0).rgb; vec3 w2 = texture(wear_t, q.yx / 190.0 + 0.3).rgb;
	vec3 c = mix(vec3(0.56, 0.545, 0.48), vec3(0.62, 0.60, 0.53), w.r);
	// panels with seams and rivets
	vec2 cell = vec2(160.0, 180.0); vec2 f = (fract(q / cell) - 0.5) * cell; float e = min(80.0 - abs(f.x), 90.0 - abs(f.y));
	c *= mix(0.35, 1.0, smoothstep(0.0, 2.2, e)); c *= 1.0 + 0.10 * smoothstep(6.0, 2.0, e) * step(f.y, 0.0);
	vec2 rv = abs(f) - vec2(68.0, 78.0); float rr = length(rv); c = mix(c, c * 0.45, smoothstep(5.2, 4.0, rr)); c = mix(c, c * 2.2, smoothstep(3.6, 2.4, length(rv + vec2(0.8))));
	// a red band with a pale line, hazard stripes at the edge
	float band = smoothstep(1.0, 0.0, abs(q.y - 360.0) - 74.0); c = mix(c, vec3(0.46, 0.125, 0.085) * (0.85 + 0.3 * w.r), band);
	c = mix(c, vec3(0.78, 0.71, 0.56), smoothstep(1.0, 0.0, abs(abs(q.y - 360.0) - 82.0) - 2.2));
	float dx = 640.0 - side * 0.0 - q.x; dx = abs(q.x - 640.0);
	float hz = step(0.5, fract((q.x * side + q.y) / 46.0)); c = mix(c, mix(vec3(0.075, 0.07, 0.065), vec3(0.70, 0.36, 0.10), hz) * (0.8 + 0.3 * w.r), smoothstep(1.0, 0.0, abs(dx - 17.0) - 13.0));
	// half a sun on each door
	vec2 d = q - vec2(640.0, 360.0); float r = length(d); float a = atan(d.y, d.x) + turn;
	float ray = smoothstep(0.02, -0.02, abs(fract(a / 6.28318 * 16.0) - 0.5) - 0.26 + (r - 96.0) * 0.0042) * step(96.0, r) * step(r, 158.0);
	c = mix(c, vec3(0.80, 0.60, 0.24), ray);
	c = mix(c, vec3(0.80, 0.60, 0.24) * (0.8 + 0.3 * w2.r), smoothstep(1.0, 0.0, r - 82.0)); c = mix(c, vec3(0.10, 0.09, 0.08), smoothstep(1.2, 0.0, abs(r - 89.0) - 4.5));
	c = mix(c, vec3(0.46, 0.125, 0.085), smoothstep(1.0, 0.0, abs(r - 44.0) - 6.0));
	// wear, streaks, shadow at the joint
	c = mix(c, vec3(0.13, 0.115, 0.10), smoothstep(0.86, 0.93, w.g * 0.55 + w2.g * 0.45) * 0.85); c *= 0.86 + 0.2 * w2.r;
	c *= mix(0.30, 1.0, smoothstep(0.0, 26.0, abs(p.x - (640.0 + side * gap))) ) * mix(0.72, 1.0, smoothstep(0.0, 260.0, p.y));
	COLOR = vec4(c * 0.80, 1.0);
}
"
var rect: ColorRect
var busy := false


func _init() -> void:
	layer = 92
	process_mode = Node.PROCESS_MODE_ALWAYS
	rect = ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var m := ShaderMaterial.new()
	m.shader = ShaderStore.of(PLATES)
	m.set_shader_parameter("wear_t", load("res://art/ui/wear.png"))
	rect.material = m
	rect.visible = false
	add_child(rect)


func _k(v: float) -> void:
	(rect.material as ShaderMaterial).set_shader_parameter("k", v)


## Closes the doors, calls `change` behind them, waits until the new page has drawn itself, opens
func through(change: Callable) -> void:
	if busy or Game.autotest:
		change.call()
		return
	busy = true
	rect.visible = true
	Snd.ui("door", 0.35, 1.5)
	var a := create_tween()
	a.tween_method(_k, 0.0, 1.0, 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await a.finished
	Snd.ui("place", 0.7)
	await get_tree().process_frame
	change.call()
	# (the pictures of the first frames take longest: the doors stay shut until it runs smoothly)
	var good := 0
	var t0 := Time.get_ticks_msec()
	var turn := 0.0
	while good < 3 and Time.get_ticks_msec() - t0 < 5000:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - f0) / 1000.0
		good = good + 1 if ms < 45.0 else 0
		turn += 0.05
		(rect.material as ShaderMaterial).set_shader_parameter("turn", turn)
	var b := create_tween()
	b.tween_method(_k, 1.0, 0.0, 0.34).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	await b.finished
	rect.visible = false
	busy = false
