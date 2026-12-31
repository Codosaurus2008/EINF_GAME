class_name UI
extends RefCounted
## Helpers for the space-themed interface: panels, buttons, labels.

## (Dec 24) The interface is made like the spacecraft (see Retro): soot-black instrument panels
## held by screws, dark keys, enamelled plates for the main thing to do; a heavy poster typeface
## for titles and buttons, a plain one for reading; no neon. Colour only means something:
## red-orange plate = the main thing to do, amber = yours / important, green = good, red = danger.
const BG := Color("#131210")
const PANEL := Color(0.083, 0.078, 0.072, 0.93)
const BORDER := Color("#b8b1a0")
const TEXT := Color("#ece5d4")
const SOFT := Color("#a9a190")
const CYAN := Color("#9db8b3")         # the pale blue-green of old laboratories
const SHARD := Color("#b3a3c4")        # violet: the shard currency
const GOLD := Color("#e0a851")
const PINK := Color("#d08c80")
const GREEN := Color("#a3bd80")
const RED := Color("#de5f49")
const GREY := Color("#524e46")
const ORANGE := Color("#d9703a")
const LINE := Color(0.93, 0.89, 0.80, 0.14)

static var _theme: Theme
static var mac := OS.get_name() == "macOS"      # (Dec 31: there is a version for Mac and Linux now)
static var _bold: Font

## All text is a bit larger than the numbers in the code (and never tiny)
const TEXT_SCALE := 1.15
const MIN_TEXT := 15


static func fs(size: int) -> int:
	return maxi(MIN_TEXT, int(round(size * TEXT_SCALE)))


## A font of the game (art/fonts, both under the SIL Open Font License); a system font if missing
## (`file` with %s where the alphabet goes: Latin, accents, Cyrillic are three files)
static func _face(file: String, fallback: Array, weight: int) -> Font:
	var all: Array[Font] = []
	for part: String in ["latin", "latin-ext", "cyrillic"]:
		var path := "res://art/fonts/%s.woff2" % (file % part)
		if ResourceLoader.exists(path):
			var r: Font = load(path) as Font
			if r:
				all.append(r)
		elif FileAccess.file_exists(path):
			var ff := FontFile.new()
			ff.data = FileAccess.get_file_as_bytes(path)
			all.append(ff)
	if not all.is_empty():
		var first: Font = all[0]
		var rest: Array[Font] = all.slice(1)
		if first.fallbacks.is_empty():
			first.fallbacks = rest
		return first
	var f := SystemFont.new()
	f.font_names = PackedStringArray(fallback)
	f.font_weight = weight
	return f


## Titles, buttons, numbers
static func bold_font() -> Font:
	if _bold == null:
		_bold = _face("russo-one-%s-400-normal", ["Segoe UI Black", "Arial Black", "Segoe UI", "Verdana"], 900)
	return _bold


static var _head: Font
static func head_font() -> Font:
	if _head == null:
		_head = _face("russo-one-%s-400-normal", ["Segoe UI Semibold", "Segoe UI", "Verdana"], 700)
	return _head


## Narrow capitals: what is printed or engraved on things
static var _narrow: Font
static func narrow_font() -> Font:
	if _narrow == null:
		_narrow = _face("pt-sans-narrow-%s-700-normal", ["Arial Narrow", "Segoe UI Semibold", "Verdana"], 700)
	return _narrow


## Every letter equally wide: teleprinter and old screens
static var _mono: Font
static func mono_font() -> Font:
	if _mono == null:
		var fv := FontVariation.new()
		fv.base_font = _face("pt-mono-%s-400-normal", ["Consolas", "Courier New"], 600)
		fv.variation_embolden = 0.55
		_mono = fv
	return _mono


static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		var fv := FontVariation.new()
		fv.base_font = _face("pt-sans-%s-400-normal", ["Segoe UI", "Trebuchet MS", "Verdana", "Arial"], 600)
		fv.variation_embolden = 0.40
		_theme.default_font = fv
		_theme.default_font_size = 20
		# thin scroll bars, quiet tooltips and lines
		for sb_t: String in ["VScrollBar", "HScrollBar"]:
			var gr := style(Color(1, 1, 1, 0.22), Color.TRANSPARENT, 3, 0)
			gr.set_content_margin_all(3)
			var bk := style(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 3, 0)
			bk.set_content_margin_all(3)
			_theme.set_stylebox("grabber", sb_t, gr)
			_theme.set_stylebox("grabber_highlight", sb_t, style(Color(1, 1, 1, 0.4), Color.TRANSPARENT, 3, 0))
			_theme.set_stylebox("grabber_pressed", sb_t, style(Color(1, 1, 1, 0.5), Color.TRANSPARENT, 3, 0))
			_theme.set_stylebox("scroll", sb_t, bk)
		var tip := style(Color("#d9cfb4"), Color("#5b5244"), 2, 1)
		_theme.set_color("font_color", "TooltipLabel", Color("#2a2621"))
		_theme.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)
		tip.set_content_margin_all(9)
		_theme.set_stylebox("panel", "TooltipPanel", tip)
		_theme.set_font_size("font_size", "TooltipLabel", 16)
		var ln := StyleBoxLine.new()
		ln.color = LINE
		_theme.set_stylebox("separator", "HSeparator", ln)
	return _theme


static func font() -> Font:
	return theme().default_font


static func style(bg: Color, border := BORDER, radius := 10, border_w := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	# (square things: only what is meant to be round stays round)
	sb.set_corner_radius_all(3 if radius > 3 and radius < 13 else radius)
	sb.set_content_margin_all(12)
	sb.anti_aliasing = true
	return sb


## Keeps a control in the top right corner with a margin (also when its size changes), so its
## rounded border is fully on screen
static func pin_top_right(c: Control, margin := 12.0, top := 12.0) -> void:
	var place := func():
		if is_instance_valid(c):
			c.position = Vector2(1280.0 - margin - c.size.x, top)
	c.resized.connect(place)
	place.call_deferred()


## A small round (i) button: shows an explanation in a little window when clicked
static func info_button(title: String, text: String, color := CYAN) -> Button:
	var b := Button.new()
	b.text = "i"
	b.custom_minimum_size = Vector2(26, 26)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", bold_font())
	b.add_theme_font_size_override("font_size", fs(14))
	b.add_theme_color_override("font_color", color.lightened(0.3))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	for st: String in ["normal", "hover", "pressed"]:
		var sb := style(Color(1, 1, 1, 0.22 if st == "hover" else 0.08), LINE, 13, 1)
		sb.set_content_margin_all(0)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func(): show_info(b, title, text, color))
	return b


## The explanation window of an (i) button: next to the button, closed by any click
static func show_info(from: Control, title: String, text: String, color := CYAN) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	from.get_tree().root.add_child(layer)
	var catcher := Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			layer.queue_free())
	layer.add_child(catcher)
	var p := panel(color)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	vb.add_child(label(title, 17, color.lightened(0.2)))
	var body := wrap_label(text, 14, TEXT, 360)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(body)
	vb.add_child(label("(click anywhere to close)", 11, SOFT))
	var at := from.get_global_rect()
	var place := func():
		if is_instance_valid(p):
			p.position = Vector2(clampf(at.position.x + at.size.x * 0.5 - p.size.x * 0.5, 12.0, 1268.0 - p.size.x),
				clampf(at.end.y + 6.0, 12.0, 708.0 - p.size.y))
	p.resized.connect(place)
	place.call_deferred()


## A small "? Guide" button: the screen's short guide stays hidden until you ask for it. Pressing
## the button opens the box (at box_at), pressing it again or "Close" hides it. The box covers
## only its own corner and never stops the game.
static func guide_button(parent: Node, title: String, text: String, color := CYAN,
		at := Vector2(12, 680), box_at := Vector2(12, 430), width := 340.0) -> Button:
	var b := button("?  Guide", color, Vector2(92, 30), 13)
	solid_back(b, color)
	b.position = at
	b.tooltip_text = "A short guide to this screen"
	b.z_index = 40
	parent.add_child(b)
	# (only the window on top shows its guide button; the one behind comes back when it closes)
	var under: Array = b.get_tree().get_nodes_in_group("guide_button").filter(func(o: Node) -> bool: return (o as Button).visible) if b.is_inside_tree() else []
	for o: Button in under:
		o.visible = false
	b.add_to_group("guide_button")
	b.tree_exiting.connect(func():
		for o: Variant in under:
			if is_instance_valid(o):
				(o as Button).visible = true)
	var box: Array = [null]
	b.pressed.connect(func():
		if box[0] != null and is_instance_valid(box[0]):
			(box[0] as Control).queue_free()
			box[0] = null
		else:
			box[0] = guide_box(parent, title, text, color, box_at, width, true))
	# (the box goes away with its button)
	b.visibility_changed.connect(func():
		if not b.visible and box[0] != null and is_instance_valid(box[0]):
			(box[0] as Control).queue_free()
			box[0] = null)
	b.tree_exiting.connect(func():
		if box[0] != null and is_instance_valid(box[0]):
			(box[0] as Control).queue_free())
	return b


## The names of the keys as they are on this computer. On a Mac, F11 belongs to the system and Ctrl + click
## is a right click: there it is Cmd + F, and Option does the same as Ctrl.
static func keys(s: String) -> String:
	return s.replace("F11", "Cmd+F").replace("F1", "fn+F1").replace("Ctrl", "Option") if mac else s


static func ctrl_held() -> bool:
	return Input.is_physical_key_pressed(KEY_CTRL) or (mac and Input.is_physical_key_pressed(KEY_ALT))


## The guide box itself (with_close: a Close button; without: hidden by a key, e.g. F1 on a planet)
static func guide_box(parent: Node, title: String, text: String, color := CYAN,
		at := Vector2(12, 430), width := 340.0, with_close := true) -> Control:
	var p := panel(color)
	p.position = at
	p.custom_minimum_size = Vector2(width, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP if with_close else Control.MOUSE_FILTER_IGNORE
	p.z_index = 50
	parent.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	vb.add_child(label(keys(title), 16, color.lightened(0.25)))
	var body := wrap_label(keys(text), 13, TEXT, width - 24.0)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(body)
	if with_close:
		var ok := button("Close", color, Vector2(90, 28), 13)
		ok.pressed.connect(p.queue_free)
		vb.add_child(ok)
	# (Dec 31: a long text moves the box up, so that its Close button is always on the screen)
	p.resized.connect(func():
		p.position.y = maxf(8.0, minf(at.y, p.get_viewport_rect().size.y - p.size.y - 8.0)))
	return p


## An instrument panel: soot-black in a worn frame, held by screws. border: the painted tab at the top
static func panel(border := BORDER) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxEmpty.new()
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	Retro.back(p, func() -> Array: return [Retro.PANEL, 0, Color(border, 0.95)])
	return p


static func button(text: String, color := CYAN, min_size := Vector2(160, 42), size := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_button_color(b, color)
	b.add_theme_font_override("font", head_font())
	b.add_theme_font_size_override("font_size", fs(size))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(click)
	return b


static func click() -> void:
	Snd.ui("tab", 0.55, randf_range(0.94, 1.05))


## The one thing to do on a screen: a solid, bright button
static func primary(text: String, color := GOLD, min_size := Vector2(200, 48), size := 18) -> Button:
	var b := button(text, color, min_size, size)
	b.set_meta("primary", true)
	set_button_color(b, color)
	return b


static func set_button_color(b: Button, color: Color) -> void:
	b.set_meta("plate", color)
	if not b.has_meta("plated"):
		b.set_meta("plated", true)
		for st: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			var em := StyleBoxEmpty.new()
			em.set_content_margin_all(12)
			b.add_theme_stylebox_override(st, em)
		Retro.back(b, func() -> Array:
			var col: Color = b.get_meta("plate")
			var st2: int = [0, 2, 1, 3, 1][b.get_draw_mode()]
			if b.has_meta("primary"):
				return [Retro.ENAMELLED, st2, plate_color(col)]
			return [Retro.DARK_KEY, st2, col])
	if b.has_meta("primary"):
		b.add_theme_color_override("font_color", Color("#fbf1dc"))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color("#f0e2c6"))
		b.add_theme_color_override("font_disabled_color", Color("#8b8272"))
	else:
		b.add_theme_color_override("font_color", TEXT.lerp(color, 0.18))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_disabled_color", Color("#777061"))
	b.queue_redraw()


## The paint of an enamelled plate for an accent colour: dark enough for cream letters
static func plate_color(c: Color) -> Color:
	if c.is_equal_approx(GOLD) or c.is_equal_approx(ORANGE):
		return Color("#b4482a")
	if c.is_equal_approx(RED):
		return Color("#8f2a22")
	if c.is_equal_approx(GREEN):
		return Color("#5f7346")
	if c.is_equal_approx(PINK):
		return Color("#8a4a44")
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	return c.darkened(clampf((l - 0.34) * 1.3, 0.0, 0.6))


static func label(text: String, size := 17, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	if size >= 20:
		l.add_theme_font_override("font", head_font())
	return l


## A small caption in capitals above a value or a group
static func caption(text: String, color := SOFT) -> Label:
	var l := label(text.to_upper(), 12, Color(color, 0.85))
	l.add_theme_font_override("font", head_font())
	l.add_theme_font_size_override("font_size", 13)
	return l


## A number with its caption (a row of these replaces a table)
static func stat(value: String, what: String, color := TEXT) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := label(value, 21, color)
	vb.add_child(v)
	vb.add_child(caption(what))
	return vb


## A key cap with what it does: [E] Open ...
static func key_hint(key: String, what: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap := PanelContainer.new()
	var sb := StyleBoxEmpty.new()
	Retro.back(cap, func() -> Array: return [Retro.ENAMELLED, 0, Retro.KEY])
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 0
	sb.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", sb)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k := label(key, 14, Color("#2a2621"))
	k.add_theme_font_override("font", bold_font())
	cap.add_child(k)
	hb.add_child(cap)
	hb.add_child(label(what, 16, TEXT))
	return hb


static func wrap_label(text: String, size := 15, color := SOFT, width := 300.0) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


## Big numbers: 1, 2, 4 ... 256
static func power_text(p: int) -> String:
	return "%d" % p


## The Feed button of a creature: the button itself is the level bar - it is filled green 1/4,
## 2/4, 3/4 as the creature is fed (4 feedings = next level) - one continuous bar, empty at first.
## It reads the creature live and redraws with the button.
static func feed_button(u: Dictionary, text: String, min_size := Vector2(160, 36), size := 13) -> Button:
	var b := button(text, GREEN, min_size, size)
	b.add_theme_color_override("font_color", Color.WHITE)
	var fill := Control.new()
	fill.show_behind_parent = true
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(fill)
	fill.draw.connect(func():
		var n: int = Game.FEEDS_PER_LEVEL
		var fed := clampi(Game.feeds(u), 0, n)
		var inner := Rect2(Vector2.ZERO, fill.size).grow(-3.0)
		if fed > 0:
			var sb := style(Color(plate_color(GREEN), 0.85), Color(GREEN, 0.0), 3, 0)
			sb.set_content_margin_all(0)
			fill.draw_style_box(sb, Rect2(inner.position, Vector2(inner.size.x * fed / float(n), inner.size.y)))
		pass)
	b.draw.connect(fill.queue_redraw)
	return b


## A row of strength symbols (point at one to see its name and effect)
static func strength_row(ids: Array, icon_size := 24.0) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	for id in ids:
		hb.add_child(strength_icon(id, icon_size))
	return hb


static func strength_icon(id: String, icon_size := 24.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(icon_size, icon_size)
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var d: Dictionary = Game.STRENGTHS[id]
	c.tooltip_text = "%s: %s" % [d["name"], d["desc"]]
	c.draw.connect(func(): Art.draw_strength_icon(c, id, c.size / 2.0, c.size.x / 2.0 - 1.0))
	return c


## Symbol + name + explanation in one line
static func strength_line(id: String, icon_size := 26.0, width := 300.0) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.add_child(strength_icon(id, icon_size))
	var d: Dictionary = Game.STRENGTHS[id]
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.add_child(label(d["name"], 14, TEXT))
	vb.add_child(wrap_label(d["desc"], 12, SOFT, width))
	hb.add_child(vb)
	return hb


## Button that shows a drawn icon instead of a word (see Art.draw_icon). Hover shows `tip`.
static func icon_button(kind: String, tip: String, color := CYAN, min_size := Vector2(56, 42)) -> Button:
	var b := button("", color, min_size)
	b.tooltip_text = tip
	b.set_meta("icon", kind)
	b.set_meta("icon_color", color.lightened(0.35))
	var ic := Control.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.draw.connect(func():
		var col: Color = b.get_meta("icon_color")
		if b.disabled:
			col = Color("#6d6759")
		Art.draw_icon(ic, b.get_meta("icon"), ic.size / 2.0, minf(ic.size.x, ic.size.y) * 0.32, col))
	b.add_child(ic)
	return b


## Change the icon (and its colour) of an icon_button
static func set_icon(b: Button, kind: String, color: Color) -> void:
	b.set_meta("icon", kind)
	b.set_meta("icon_color", color.lightened(0.35))
	set_button_color(b, color)
	for c in b.get_children():
		(c as Control).queue_redraw()


## A drawn icon (see Art.draw_icon), e.g. "coin" or "gem"
static func icon(kind: String, icon_size := 22.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(icon_size, icon_size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): Art.draw_icon(c, kind, c.size / 2.0, c.size.x * 0.45, Color.WHITE))
	return c


## Coins, gems and shards side by side (labels returned so they can be updated)
static func currency_row(icon_size := 22.0, text_size := 17) -> Array:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(icon("coin", icon_size))
	var cl := label("0", text_size, GOLD)
	hb.add_child(cl)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	hb.add_child(gap)
	hb.add_child(icon("gem", icon_size))
	var gl := label("0", text_size, Color("#b9d3cf"))
	hb.add_child(gl)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(10, 0)
	hb.add_child(gap2)
	hb.add_child(icon("shard", icon_size))
	var sl := label("0", text_size, SHARD)
	sl.tooltip_text = "Shards: made by the shard mines on freed planets"
	hb.add_child(sl)
	return [hb, cl, gl, sl]


## (Dec 22) A dark, nearly opaque face for a button that floats over a bright picture (the
## battlefield, a planet): the see-through default was hard to read there
static func solid_back(b: Button, color: Color) -> void:
	# (Dec 24: the keys are solid now)
	set_button_color(b, color)


## A row / card in a list: quiet, brighter when chosen
static func card(picked := false, accent := GOLD) -> StyleBoxFlat:
	return style(Color(0.93, 0.88, 0.78, 0.13 if picked else 0.055), Color(accent, 0.85) if picked else LINE, 10, 2 if picked else 1)


## (Dec 24) Paper: index cards with animals on them. Ink colours for what is written there
const INK := Color("#2c2721")
const INK_SOFT := Color("#6d5f49")
const INK_GREEN := Color("#4a6630")
const INK_RED := Color("#9a2f23")
const INK_GOLD := Color("#91590f")

## Turns a panel or a button into an index card; look() gives [state, colour of the frame]
static func paper(c: Control, look: Callable, margin := 8.0) -> void:
	var em := StyleBoxEmpty.new()
	em.set_content_margin_all(margin)
	for st: String in (["normal", "hover", "pressed", "hover_pressed", "disabled"] if c is Button else ["panel"]):
		c.add_theme_stylebox_override(st, em)
	Retro.back(c, func() -> Array:
		var q: Array = look.call()
		return [Retro.PAPER, int(q[0]), q[1]])


## A thin progress bar
static func bar_styles(pb: ProgressBar, color: Color) -> void:
	var bg := style(Color(1, 1, 1, 0.10), Color.TRANSPARENT, 4, 0)
	bg.set_content_margin_all(0)
	var fg := style(color, Color.TRANSPARENT, 4, 0)
	fg.set_content_margin_all(0)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
