class_name Icons
extends RefCounted
## (Dec 24) The small pictures of the game - tools, money, elements, strengths. Every one was modelled
## in 3D (or cast as an enamel pin) and photographed; here they are only looked up and drawn.

static var _t := {}


static func has(id: String) -> bool:
	return ResourceLoader.exists("res://art/icons/%s.png" % id)


static func tex(id: String) -> Texture2D:
	if not _t.has(id):
		_t[id] = load("res://art/icons/%s.png" % id) if has(id) else null
	return _t[id]


## Draws the picture into a square with middle c and half width r
static func draw(ci: CanvasItem, id: String, c: Vector2, r: float, tint := Color.WHITE) -> bool:
	var x := tex(id)
	if x == null:
		return false
	ci.draw_texture_rect(x, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, tint)
	return true


## The picture as a control of its own
static func view(id: String, size := 32.0) -> TextureRect:
	var v := TextureRect.new()
	v.texture = tex(id)
	v.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.custom_minimum_size = Vector2(size, size)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v
