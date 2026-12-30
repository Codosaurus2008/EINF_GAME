class_name Scanner
extends Node3D
## (Dec 24) Tool 2: the wrist scanner. A fan of light opens from your left wrist and sweeps over
## the animal; then what the suit has learned hangs beside your view for a while - no window, no
## mouse, you can keep walking. The first scan fills the animal's page in the field guide.

const RANGE := 30.0
const TIME := 1.25

const SWEEP := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform vec3 base;
uniform vec3 up = vec3(0.0, 1.0, 0.0);
uniform float high = 1.0;
uniform float k = 0.0;
uniform float fade = 1.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float y = dot(wp - base, up) / high;
	float d = y - k;
	float line = exp(-d * d * 900.0) * 1.6 + exp(-abs(d) * 9.0) * step(d, 0.0) * 0.55;
	float grid = smoothstep(0.86, 0.98, abs(fract(y * 26.0) * 2.0 - 1.0)) * step(d, 0.0) * 0.28;
	float f = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.5) * step(d, 0.02) * 0.5;
	ALBEDO = tint.rgb * (line + grid + f) * fade;
	ALPHA = 1.0;
}
"
const FAN := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform float fade = 1.0;
void fragment() {
	float l = smoothstep(0.75, 1.0, abs(fract(UV.x * 7.0 + TIME * 0.6) * 2.0 - 1.0));
	ALBEDO = tint.rgb * (0.10 + 0.35 * l) * UV.y * fade;
	ALPHA = 1.0;
}
"

var es: ExploreScreen
var world: SphereWorld
var what: Node3D = null           # what is being scanned (Interactable)
var t := -1.0
var aim: Interactable = null      # what a scan would look at now
var fan: MeshInstance3D
var fan_mat: ShaderMaterial
var sweep: ShaderMaterial
var tint := Color("#b4dea2")          # phosphor
var card: Control = null
var card_t := 0.0
var card_len := 9.0
var photo: AnimalPhoto
var _info := {}


func setup(s: ExploreScreen) -> void:
	es = s
	world = s.world
	name = "Scanner"
	photo = AnimalPhoto.new()
	photo.px = Vector2i(420, 300)
	es.add_child(photo)
	var sh := ShaderStore.of(SWEEP)
	sweep = ShaderMaterial.new()
	sweep.shader = sh
	sweep.set_shader_parameter("tint", tint)
	var fsh := ShaderStore.of(FAN)
	fan_mat = ShaderMaterial.new()
	fan_mat.shader = fsh
	fan_mat.set_shader_parameter("tint", tint)
	fan = MeshInstance3D.new()
	fan.mesh = ImmediateMesh.new()
	fan.material_override = fan_mat
	fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fan.visible = false
	add_child(fan)


## The animal or thing nearest to the middle of the view
func find_aim() -> Interactable:
	if es.mode != "foot" or es.window != null or es.quests != null:
		return null
	var e := es.cam.global_position
	var ld := -es.cam.global_basis.z
	var best: Interactable = null
	var best_s := 1e9
	for a: Interactable in world.animals + world.objects:
		if not is_instance_valid(a):
			continue
		var w := a as Wildlife
		var sz := w.size if w else 0.6
		if w and (w.held or not w.visible or (w.loc == "burrow" and w.submerged > 0.5)):
			continue
		var c := a.global_position + a.global_position.normalized() * sz * 0.4
		var to := c - e
		var along := to.dot(ld)
		if along < 0.3 or along > (RANGE if w else 9.0):
			continue
		var off := (to - ld * along).length()
		var ok := 0.35 + sz * 0.7 + along * 0.05
		if off > ok:
			continue
		var s := off / ok + along * 0.03
		if s < best_s:
			best_s = s
			best = a
	return best


## Key 2
func scan() -> void:
	if t >= 0.0:
		return
	var a := find_aim()
	if a == null:
		es.show_toast("Look at an animal, a crystal or anything strange and scan it.", UI.SOFT)
		return
	what = a
	t = 0.0
	es.explorer.suit.play_l("scan", TIME + 0.4)
	world.play_sfx("scan", 0.5)
	if a is Wildlife and (a as Wildlife).fauna != null:
		for m in (a as Wildlife).skel.get_children():
			if m is MeshInstance3D and m.name != "fur":
				(m as MeshInstance3D).material_overlay = sweep


func _stop() -> void:
	if is_instance_valid(what) and what is Wildlife and (what as Wildlife).fauna != null:
		for m in (what as Wildlife).skel.get_children():
			if m is MeshInstance3D:
				(m as MeshInstance3D).material_overlay = null
	what = null
	t = -1.0
	fan.visible = false


func update(delta: float) -> void:
	aim = find_aim() if int(es.t * 12.0) != int((es.t - delta) * 12.0) else aim
	if card != null:
		card_t += delta
		if card_t > card_len:
			card.queue_free()
			card = null
		else:
			card.queue_redraw()
	if t < 0.0:
		return
	if not is_instance_valid(what) or es.mode != "foot":
		_stop()
		return
	t += delta
	var k := clampf(t / TIME, 0.0, 1.0)
	var p := what.global_position
	var u := p.normalized()
	var sz: float = (what as Wildlife).size if what is Wildlife else 0.7
	var hi := maxf(sz * 1.25, 0.12)
	var base := p - u * sz * 0.08
	sweep.set_shader_parameter("base", base)
	sweep.set_shader_parameter("up", u)
	sweep.set_shader_parameter("high", hi)
	var kk := 1.08 - absf(fposmod(k * 2.0, 2.0) - 1.0) * 1.16
	sweep.set_shader_parameter("k", kk)
	var fd := smoothstep(0.0, 0.1, k) * (1.0 - smoothstep(0.92, 1.0, k))
	sweep.set_shader_parameter("fade", fd)
	fan_mat.set_shader_parameter("fade", fd)
	# the fan of light: from the wrist to a line across the animal
	var from := es.explorer.suit.wrist_point(es.first_person)
	var cen := base + u * hi * clampf(kk, 0.0, 1.0)
	var side := (cen - from).cross(u).normalized() * maxf(sz * 0.62, 0.12)
	var im := fan.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Array in [[from, 0.5, 0.0], [cen - side, 0.0, 1.0], [cen + side, 1.0, 1.0]]:
		im.surface_set_uv(Vector2(v[1], v[2]))
		im.surface_add_vertex(v[0])
	im.surface_end()
	fan.visible = true
	if k >= 1.0:
		var a := what as Interactable
		_stop()
		_done(a)


func _done(a: Interactable) -> void:
	var is_new := Game.mark_found(world.pid, a.key)
	world.play_sfx("scan_done", 0.5)
	_info = {"new": is_new, "title": a.title, "rows": []}
	var rows: Array = _info["rows"]
	if a is Wildlife:
		var w := a as Wildlife
		var tp := Nature.temper(w.species_id, w.sp)
		_info["id"] = w.species_id
		_info["temper"] = tp
		_info["sub"] = "Native to %s" % es.pl["name"]
		_info["desc"] = str(w.sp["desc"])
		rows.append(["Temper", str(Nature.TEMPER_NAME[tp]), Color(str(Nature.TEMPER_COLOR[tp]))])
		if tp == "danger":
			rows.append(["Warning sign", "It %s." % str((Nature.DANGER[w.species_id] as Array)[3]), Color("#ff9a80")])
		rows.append(["Lives on", Nature.diet(w.species_id, world.pid), UI.TEXT])
		var kg := Nature.weight(w.sp)
		rows.append(["Size", "%.0f cm   ·   about %s" % [w.size * 100.0, ("%.0f kg" % kg) if kg >= 1.0 else "%.0f g" % (kg * 1000.0)], UI.TEXT])
		if tp != "rooted":
			var need := Nature.orbs_needed(w.species_id)
			rows.append(["Fusion", "%s, brings %d %%   ·   %s" % [AnimalTraits.fuse_word(w.species_id), int(round(AnimalTraits.fusibility(w.species_id) * 100.0)),
				"one orb" if need == 1 else "takes %d orbs in a row" % need], UI.GOLD])
			if Orders.is_wanted(world.pid, w.species_id) and Orders.wanted_state(w.species_id) == 0:
				rows.append(["Wanted", "%d shards for the first one you catch" % Orders.wanted_pay(world.pid, w.species_id), UI.SHARD])
		if w.rideable():
			rows.append(["Riding", "Strong enough to carry you (3)", UI.GOLD])
		var tr := CatchTraits.on_planet(world, w, w.aquatic())
		if tr != "":
			rows.append(["Caught now", CatchTraits.label(tr), CatchTraits.color(tr)])
	else:
		_info["sub"] = "Found on %s" % es.pl["name"]
		_info["desc"] = str((a as FieldObject).def["desc"]) if a is FieldObject else a.prompt()
	if is_new:
		var coins := 25 * (es.planet_n + 1)
		Game.coins += coins
		Game.changed.emit()
		var pr: Array = Game.guide_progress(world.pid)
		_info["note"] = "New page in the field guide   ·   %d / %d   ·   +%d coins" % [pr[0], pr[1], coins]
	_open_card()


# ---------------------------------------------------------------- the card of light beside your view
func _open_card() -> void:
	if card != null:
		card.queue_free()
	card = Control.new()
	card.position = Vector2(884, 118)
	card.size = Vector2(370, 470)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(_draw_card.bind(card))
	es.add_child(card)
	es.move_child(card, es.toolbar.get_index())
	card_t = 0.0
	card_len = 12.0 if bool(_info["new"]) else 8.0
	if _info.has("id"):
		var pic := TextureRect.new()
		pic.position = Vector2(16, 58)
		pic.size = Vector2(338, 190)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(pic)
		photo.into(pic, str(_info["id"]))


func _draw_card(c: Control) -> void:
	if c != card:
		return                                # (an old card on its last picture)
	var a := smoothstep(0.0, 0.25, card_t) * (1.0 - smoothstep(card_len - 0.8, card_len, card_t))
	c.modulate.a = a
	var open := smoothstep(0.0, 0.35, card_t)
	c.pivot_offset = Vector2(370, 235)
	# (Dec 24) an index card slides in from the right and comes to rest a little crooked
	c.scale = Vector2.ONE
	c.position.x = lerpf(1290.0, 884.0, 1.0 - pow(1.0 - open, 3.0))
	c.rotation = lerpf(0.10, -0.012, 1.0 - pow(1.0 - open, 2.0))
	var w := c.size.x
	var has_pic := _info.has("id")
	var y := 262.0 if has_pic else 74.0
	# how tall it gets
	var f := UI.font()
	var hf := UI.head_font()
	var rows: Array = _info["rows"]
	var h := y + 8.0
	var dl := _wrap(str(_info["desc"]), f, 13, w - 34.0)
	h += dl.size() * 17.0 + 10.0
	var wr: Array = []
	for r: Array in rows:
		var ls := _wrap(str(r[1]), f, 13, w - 128.0)
		wr.append(ls)
		h += ls.size() * 17.0 + 7.0
	if _info.has("note"):
		h += 30.0
	h += 8.0
	if _paper == null or not c.has_meta("paper"):
		_paper = Retro.Plate.new(c)
		c.set_meta("paper", true)
	_paper.clear()
	_paper.paint(Rect2(0, 0, w, h), Retro.PAPER, 0, UI.INK_SOFT)
	c.draw_string(hf, Vector2(20, 33), str(_info["title"]), HORIZONTAL_ALIGNMENT_LEFT, w - 40.0, 21, UI.INK)
	c.draw_string(f, Vector2(20, 50), str(_info["sub"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.INK_SOFT)
	c.draw_string(UI.narrow_font(), Vector2(w - 170, 50), "КАРТОЧКА No %03d" % (absi(hash(str(_info["title"]))) % 900 + 41), HORIZONTAL_ALIGNMENT_RIGHT, 150, 12, UI.INK_SOFT)
	if has_pic:
		var tc := Color(str(Nature.TEMPER_COLOR[_info["temper"]]))
		c.draw_rect(Rect2(16, 58, w - 32, 190), Color(0.30, 0.24, 0.16, 0.10))
		for i in 18:
			c.draw_line(Vector2(16 + i * (w - 32) / 17.0, 58), Vector2(16 + i * (w - 32) / 17.0, 248), Color(0.35, 0.25, 0.15, 0.10), 1.0)
		for i in 10:
			c.draw_line(Vector2(16, 58 + i * 21.1), Vector2(w - 16, 58 + i * 21.1), Color(0.35, 0.25, 0.15, 0.10), 1.0)
		c.draw_rect(Rect2(16, 58, w - 32, 190), Color(UI.INK_SOFT, 0.6), false, 1.0)
		c.draw_rect(Rect2(16, 246, w - 32, 3), _ink(tc))
	y += 14.0
	for ln: String in dl:
		c.draw_string(f, Vector2(18, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.INK)
		y += 17.0
	y += 8.0
	for i in rows.size():
		var r: Array = rows[i]
		c.draw_string(f, Vector2(18, y), str(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.INK_SOFT)
		for ln2: String in wr[i]:
			c.draw_string(f, Vector2(112, y), ln2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, _ink(r[2]))
			y += 17.0
		y += 7.0
	if _info.has("note"):
		c.draw_line(Vector2(18, y - 10.0), Vector2(w - 18, y - 10.0), Color(UI.INK_SOFT, 0.5), 1.0)
		c.draw_string(f, Vector2(18, y + 8.0), str(_info["note"]), HORIZONTAL_ALIGNMENT_LEFT, w - 34.0, 12, UI.INK_GOLD)
	# the stamp comes down when the card lies still
	if bool(_info["new"]) and card_t > 0.55:
		var sk := smoothstep(0.55, 0.68, card_t)
		var red := Color(0.62, 0.13, 0.09, 0.86 * sk)
		var sc := lerpf(1.9, 1.0, sk)
		c.draw_set_transform(Vector2(w - 78, 92), -0.24, Vector2(sc, sc))
		c.draw_rect(Rect2(-62, -23, 124, 46), red, false, 3.0)
		c.draw_rect(Rect2(-57, -18, 114, 36), red, false, 1.2)
		c.draw_string(UI.bold_font(), Vector2(-60, 1), "NEW", HORIZONTAL_ALIGNMENT_CENTER, 120, 19, red)
		c.draw_string(UI.narrow_font(), Vector2(-60, 14), "НОВЫЙ ВИД", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, red)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A light colour of the interface as printer's ink on paper
static func _ink(c: Color) -> Color:
	if c.is_equal_approx(UI.TEXT):
		return UI.INK
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	return Retro.film_color(c).darkened(clampf((l - 0.25) * 1.05, 0.0, 0.70))


var _paper: Retro.Plate

static func _wrap(text: String, f: Font, sz: int, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.replace("\n", " ").split(" ", false):
		var tryl := word if line == "" else line + " " + word
		if f.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w and line != "":
			out.append(line)
			line = word
		else:
			line = tryl
	if line != "":
		out.append(line)
	return out
