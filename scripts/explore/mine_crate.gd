class_name MineCrate
extends Interactable
## The shard mine equipment as a real thing: a heavy metal crate with a glowing shard crystal on
## each side. It stands next to your capsule (or falls down in a supply pod when you order it).
## Pick it up (1), carry it to where the mine should stand and put it down (1) - there it
## unfolds into the shard mine.

var look: Node3D
var t := 0.0
var glow_mat: StandardMaterial3D


func setup(accent: Color) -> void:
	title = "Mine crate"
	key = "mine_crate"
	reach = 3.0
	look = Node3D.new()
	add_child(look)
	var c := Color("#cfe6da").lerp(accent, 0.35)
	glow_mat = WorldProps.std(c, 0.2, 0.0, c, 1.6).duplicate() as StandardMaterial3D
	# (Dec 24) an orange transport box: ribs, steel corners, locks, straps, a window with a shard
	var k := Suit.Kit.new()
	k.add(Suit.rbox(Vector3(0.40, 0.25, 0.275), 0.035, 3), Retro.ORANGE, Suit.SHELL, Suit.at(Vector3(0, 0.27, 0)))
	k.add(Suit.rbox(Vector3(0.408, 0.018, 0.283), 0.012, 2), Color("#37332d"), Suit.RUBBER, Suit.at(Vector3(0, 0.38, 0)))
	for x: float in [-0.24, 0.24]:
		k.add(Suit.rbox(Vector3(0.028, 0.256, 0.283), 0.016, 2), Color("#4c4e4d"), Suit.SHELL, Suit.at(Vector3(x, 0.27, 0)))
		for sz: float in [-1.0, 1.0]:
			k.add(Suit.rbox(Vector3(0.030, 0.045, 0.016), 0.008, 1), Retro.BRASS, Suit.METAL, Suit.at(Vector3(x, 0.37, sz * 0.292)))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for y: float in [0.05, 0.49]:
				k.add(Suit.rbox(Vector3(0.055, 0.045, 0.055), 0.020, 2), Suit.GREY, Suit.METAL, Suit.at(Vector3(sx * 0.365, y, sz * 0.24)))
		k.add(Suit.hose([Vector3(sx * 0.395, 0.33, -0.12), Vector3(sx * 0.45, 0.33, -0.11), Vector3(sx * 0.45, 0.33, 0.11), Vector3(sx * 0.395, 0.33, 0.12)], 0.016, 8), Suit.GREY, Suit.METAL)
	for sz: float in [-1.0, 1.0]:
		k.add(Suit.turned([Vector2(0.075, 0.0), Vector2(0.080, 0.018), Vector2(0.100, 0.018), Vector2(0.106, 0.0)], 24), Retro.BRASS, Suit.METAL, Suit.at(Vector3(0, 0.24, sz * 0.274), Vector3(sz * PI * 0.5, 0, 0)))
		k.add(Suit.turned([Vector2(0.001, 0.0), Vector2(0.078, 0.0)], 24), Color("#1a1816"), Suit.RUBBER, Suit.at(Vector3(0, 0.24, sz * 0.277), Vector3(sz * PI * 0.5, 0, 0)))
		WorldProps.part(look, WorldProps.cyl(0.0, 0.035, 0.11, 6), glow_mat, Vector3(0, 0.24, sz * 0.285), Vector3(0, 0, 0.3), Vector3(1, 1, 0.4))
		var lb := Label3D.new()
		lb.text = "ШАХТА"
		lb.font = UI.bold_font()
		lb.font_size = 40
		lb.pixel_size = 0.0012
		lb.modulate = Color("#e9dfc6")
		lb.outline_size = 0
		lb.shaded = true
		lb.double_sided = false
		lb.position = Vector3(0, 0.445, sz * 0.2765)
		lb.rotation.y = 0.0 if sz > 0.0 else PI
		lb.visibility_range_end = 12.0
		look.add_child(lb)
	k.add(Suit.ball(0.028, 10, 8), Color("#c2923a"), Suit.PLASTIC, Suit.at(Vector3(0.30, 0.525, 0.12)))
	look.add_child(BuildSite.kit_node(k, 0.9))
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 0.5
	l.omni_range = 3.0
	l.position = Vector3(0, 0.8, 0)
	look.add_child(l)
	add_hitbox(0.55, Vector3(0, 0.3, 0))


func prompt() -> String:
	return "Shard mine crate      [G]  Pick up"


func interact(screen: Node) -> void:
	screen.call("open_crate", self)


func _process(delta: float) -> void:
	var _pt := Time.get_ticks_usec()
	_update_frame(delta)
	Prof.add("mine_crate", _pt)


func _update_frame(delta: float) -> void:
	t += delta
	if glow_mat:
		glow_mat.emission_energy_multiplier = 1.4 + sin(t * 2.5) * 0.5
