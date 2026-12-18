class_name MineCrate
extends Interactable
## The shard mine equipment as a real thing: a heavy metal crate with a glowing shard crystal on
## each side. It stands next to your capsule (or falls down in a supply pod when you order it).
## Pick it up (G), carry it to where the mine should stand and put it down (G) - there it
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
	var metal := WorldProps.std(Color("#3a4258"), 0.45, 0.8)
	var dark := WorldProps.std(Color("#1a1e2a"), 0.6, 0.6)
	var brass := WorldProps.std(Color("#c79a4a"), 0.3, 1.0)
	var c := Color("#7ff5ff").lerp(accent, 0.35)
	glow_mat = WorldProps.std(c, 0.2, 0.0, c, 2.6).duplicate() as StandardMaterial3D
	# the crate: a box with dark corner posts, brass bands and handles
	WorldProps.part(look, WorldProps.box(Vector3(0.8, 0.5, 0.55)), metal, Vector3(0, 0.27, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			WorldProps.part(look, WorldProps.box(Vector3(0.07, 0.54, 0.07)), dark, Vector3(sx * 0.39, 0.27, sz * 0.265))
		# handles on the short sides
		WorldProps.part(look, WorldProps.box(Vector3(0.04, 0.05, 0.3)), brass, Vector3(sx * 0.43, 0.38, 0))
	for y: float in [0.08, 0.46]:
		WorldProps.part(look, WorldProps.box(Vector3(0.82, 0.04, 0.57)), brass, Vector3(0, y, 0))
	# a glowing shard crystal on the front, the back and the lid
	for sz: float in [-1.0, 1.0]:
		WorldProps.part(look, WorldProps.cyl(0.0, 0.07, 0.24, 6), glow_mat, Vector3(0, 0.28, sz * 0.28), Vector3(0, 0, 0))
	WorldProps.part(look, WorldProps.cyl(0.0, 0.09, 0.22, 6), glow_mat, Vector3(0, 0.63, 0))
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 0.8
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
		glow_mat.emission_energy_multiplier = 2.0 + sin(t * 2.5) * 0.8
