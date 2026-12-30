class_name Mosaic
extends Control
## The wall mosaic of the ship as a flat picture (title page): 21 000 little stones, each lies a
## little crooked and shines at its own angle. A lamp follows the mouse over the relief.
## (Drawn and laid by a script: an own composition, see gen/art.py and gen/mosaic.py.)

const SIZE := Vector2(2200, 1000)
const FLAT := "shader_type canvas_item;
uniform sampler2D hgt : filter_linear;
uniform vec2 lamp = vec2(0.55, 0.30);
uniform float power = 1.0;
uniform float shade = 0.0;          // how dark the left side gets (for text)
void fragment() {
	vec2 px = 1.0 / vec2(textureSize(hgt, 0));
	float hc = texture(hgt, UV).r;
	vec2 s = vec2(texture(hgt, UV - vec2(px.x, 0.0)).r - texture(hgt, UV + vec2(px.x, 0.0)).r, texture(hgt, UV - vec2(0.0, px.y)).r - texture(hgt, UV + vec2(0.0, px.y)).r);
	float id = floor(hc * 60.0);
	vec2 tilt = fract(sin(vec2(id * 12.9 + 1.0, id * 78.2 + 3.0)) * 43758.5) - 0.5;
	vec3 n = normalize(vec3(s * 1.5 + tilt * 0.24 * step(0.30, hc), 1.0));
	vec3 c = texture(TEXTURE, UV).rgb;
	vec2 d = (lamp - UV) * vec2(2.2, 1.0);
	float r2 = dot(d, d);
	vec3 l = normalize(vec3(d, 0.30));
	float fall = 1.0 / (1.0 + r2 * 3.2);
	float dif = max(dot(n, l), 0.0);
	float sp = pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 46.0);
	vec3 warm = vec3(1.0, 0.86, 0.66);
	c = c * (0.40 + warm * dif * fall * 1.55 * power) + warm * sp * fall * 0.42 * power * step(0.30, hc) * (0.35 + dot(c, vec3(0.6)));
	c *= mix(1.0, smoothstep(0.02, 0.62, SCREEN_UV.x) * 0.86 + 0.14, shade);
	vec2 v = SCREEN_UV - 0.5;
	c *= 1.0 - dot(v, v) * 0.9;
	COLOR = vec4(c, 1.0);
}
"
## The same on a wall in the hall
const WALL := "shader_type spatial;
render_mode cull_back;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D hgt : filter_linear_mipmap;
void fragment() {
	vec2 px = 1.0 / vec2(textureSize(hgt, 0));
	float hc = texture(hgt, UV).r;
	vec2 s = vec2(texture(hgt, UV - vec2(px.x, 0.0)).r - texture(hgt, UV + vec2(px.x, 0.0)).r, texture(hgt, UV - vec2(0.0, px.y)).r - texture(hgt, UV + vec2(0.0, px.y)).r);
	float id = floor(hc * 60.0);
	vec2 tilt = (fract(sin(vec2(id * 12.9 + 1.0, id * 78.2 + 3.0)) * 43758.5) - 0.5) * step(0.30, hc) * clamp(1.0 - fwidth(UV.x) * 420.0, 0.15, 1.0);
	NORMAL = normalize(NORMAL + TANGENT * (s.x + tilt.x * 0.22) + BINORMAL * (s.y + tilt.y * 0.22));
	ALBEDO = texture(pic, UV).rgb * 1.10;
	ROUGHNESS = 0.32; SPECULAR = 0.55;
}
"
static var _wall: ShaderMaterial
var mat: ShaderMaterial
var pic: Texture2D
var at := Vector2(0.55, 0.28)
var t := 0.0
var pan := Vector2.ZERO


static func wall_mat() -> ShaderMaterial:
	if _wall == null:
		_wall = ShaderMaterial.new()
		_wall.shader = ShaderStore.of(WALL)
		_wall.set_shader_parameter("pic", load("res://art/ui/mosaic.webp"))
		_wall.set_shader_parameter("hgt", load("res://art/ui/mosaic_h.webp"))
	return _wall


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic = load("res://art/ui/mosaic.webp")
	mat = ShaderMaterial.new()
	mat.shader = ShaderStore.of(FLAT)
	mat.set_shader_parameter("hgt", load("res://art/ui/mosaic_h.webp"))
	material = mat


func _process(delta: float) -> void:
	t += delta
	var m := (get_local_mouse_position() / Vector2(1280, 720)).clamp(Vector2.ZERO, Vector2.ONE)
	pan = pan.lerp((m - Vector2(0.5, 0.5)) * -14.0, minf(1.0, delta * 2.0))
	var r := _rect()
	var want := (m * Vector2(1280, 720) - r.position) / r.size
	at = at.lerp(want, minf(1.0, delta * 3.0))
	mat.set_shader_parameter("lamp", at)
	# an old bulb: it hums, and now and then it dips
	mat.set_shader_parameter("power", 1.0 + 0.015 * sin(t * 37.0) - 0.10 * smoothstep(0.985, 1.0, sin(t * 0.9) * sin(t * 2.3 + 1.0)))
	queue_redraw()


## The pilot stands right of the middle, the text has the left
func _rect() -> Rect2:
	var h := 808.0
	var w := h * SIZE.x / SIZE.y
	return Rect2(Vector2(905.0 - w * 0.536, 730.0 - h) + pan, Vector2(w, h))


func _draw() -> void:
	draw_texture_rect(pic, _rect(), false)
