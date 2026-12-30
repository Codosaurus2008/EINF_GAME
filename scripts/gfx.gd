class_name Gfx
## (Dec 25) How the picture is drawn: "sharp" keeps it at (nearly) the full resolution of the screen -
## sixty pictures per second if the computer can, otherwise an even thirty; "fluid" wants sixty and draws
## the picture coarser for it. The choice (Esc menu) and what this computer managed on every planet are
## kept in user://picture.json, so that the next landing begins with the right settings at once.

const FILE := "user://picture.json"
static var mode := "sharp"
static var last := {}                # planet|mode -> [resolution, detail, even thirty, edges]
static var _read := false
static var plain := false          # (a test on a computer without a graphics chip: no smooth edges)


static func setup() -> void:
	if _read:
		return
	_read = true
	if not FileAccess.file_exists(FILE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if typeof(d) == TYPE_DICTIONARY:
		mode = "fluid" if str((d as Dictionary).get("mode", "sharp")) == "fluid" else "sharp"
		var l: Variant = (d as Dictionary).get("last", {})
		if typeof(l) == TYPE_DICTIONARY:
			last = l


static func sharp() -> bool:
	setup()
	return mode == "sharp"


static func save() -> void:
	if Game.autotest:
		return
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"mode": mode, "last": last}))


static func choose(m: String) -> void:
	setup()
	mode = m
	save()


## The coarsest a picture may get (1 = every pixel of the screen)
static func low() -> float:
	return 0.72 if sharp() else 0.62


## So many pixels are drawn in 3D at most
static func budget() -> float:
	return 2.6e6 if sharp() else 1.7e6


## (the list starts anew when the pictures have become much cheaper: what a planet needed before says nothing)
static func key(pid: String) -> String:
	return "%s|%s|e" % [pid, mode]


static func remember(pid: String, res: float, detail: float, thirty: bool, edges: int) -> void:
	setup()
	last[key(pid)] = [snappedf(res, 0.01), snappedf(detail, 0.01), thirty, edges]
	save()


static func recall(pid: String) -> Array:
	setup()
	var l: Variant = last.get(key(pid))
	if typeof(l) == TYPE_ARRAY and (l as Array).size() == 4:
		return [clampf(float(l[0]), low(), 1.0), clampf(float(l[1]), 0.70, 1.0), bool(l[2]), clampi(int(l[3]), 0, 2)]
	return [0.9, 0.9, false, 1] if sharp() else [0.8, 0.9, false, 0]


## How long a planet takes to build on this computer (s of work): the film of the landing starts accordingly
static func build_time(pid: String) -> float:
	setup()
	return float(last.get("build|" + pid, 0.0))


static func built(pid: String, secs: float) -> void:
	setup()
	var was := float(last.get("build|" + pid, 0.0))
	last["build|" + pid] = snappedf(secs if was <= 0.0 else lerpf(was, secs, 0.6), 0.01)
	save()


## A last pass over the 3D picture: edges get their contrast back after it was drawn a little coarser than
## the screen (contrast adaptive: what is crisp already stays as it is, nothing gets a bright rim)
## (Dec 26) And without 4x edges (they cost a third of the picture's time) the stairs along every edge are
## smoothed here first: where the brightness jumps, the picture is mixed along the edge (fx = 1).
const CRISP := "shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear;
uniform float k = 0.6;
uniform float fx = 0.0;
uniform float px = 1.0;            // how wide a pixel of the 3D picture is on the screen
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
void fragment() {
	vec2 d = SCREEN_PIXEL_SIZE;
	vec3 e = textureLod(scr, SCREEN_UV, 0.0).rgb;
	vec3 a = textureLod(scr, SCREEN_UV + vec2(0.0, -d.y), 0.0).rgb; vec3 b = textureLod(scr, SCREEN_UV + vec2(-d.x, 0.0), 0.0).rgb;
	vec3 c = textureLod(scr, SCREEN_UV + vec2(d.x, 0.0), 0.0).rgb; vec3 f = textureLod(scr, SCREEN_UV + vec2(0.0, d.y), 0.0).rgb;
	// (never leave early in here: a canvas shader that does so does not compile, and the whole picture is white)
	bool done = false;
	if (fx > 0.5) {
		vec2 h = d * px * 0.75;
		float nw = lum(textureLod(scr, SCREEN_UV + vec2(-h.x, -h.y), 0.0).rgb); float ne = lum(textureLod(scr, SCREEN_UV + vec2(h.x, -h.y), 0.0).rgb);
		float sw = lum(textureLod(scr, SCREEN_UV + vec2(-h.x, h.y), 0.0).rgb); float se = lum(textureLod(scr, SCREEN_UV + vec2(h.x, h.y), 0.0).rgb);
		float m = lum(e);
		float mn = min(m, min(min(nw, ne), min(sw, se)));
		float mx = max(m, max(max(nw, ne), max(sw, se)));
		if (mx - mn > max(0.035, mx * 0.11)) {
			vec2 g = vec2((sw + se) - (nw + ne), (nw + sw) - (ne + se));
			float cut = 1.0 / (min(abs(g.x), abs(g.y)) + max((nw + ne + sw + se) * 0.03, 0.008));
			g = clamp(g * cut, vec2(-6.0), vec2(6.0)) * d * px;
			vec3 n1 = 0.5 * (textureLod(scr, SCREEN_UV + g * (-1.0 / 6.0), 0.0).rgb + textureLod(scr, SCREEN_UV + g * (1.0 / 6.0), 0.0).rgb);
			vec3 n2 = n1 * 0.5 + 0.25 * (textureLod(scr, SCREEN_UV - g * 0.5, 0.0).rgb + textureLod(scr, SCREEN_UV + g * 0.5, 0.0).rgb);
			float l2 = lum(n2);
			COLOR = vec4((l2 < mn || l2 > mx) ? n1 : n2, 1.0);
			done = true;
		}
	}
	if (!done) {
		float lo = min(e.g, min(min(a.g, b.g), min(c.g, f.g)));
		float hi = max(e.g, max(max(a.g, b.g), max(c.g, f.g)));
		float w = -sqrt(clamp(min(lo, 1.0 - hi) / max(hi, 0.001), 0.0, 1.0)) * mix(0.10, 0.20, k);
		COLOR = vec4(clamp((e + (a + b + c + f) * w) / (1.0 + 4.0 * w), 0.0, 1.0), 1.0);
	}
}
"

static func crisp(parent: Node) -> ColorRect:
	var l := CanvasLayer.new()
	l.name = "Crisp"
	l.layer = -1
	parent.add_child(l)
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = ShaderStore.of(CRISP)
	r.material = m
	l.add_child(r)
	return r
