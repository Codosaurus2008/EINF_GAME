class_name BattleActors
extends Node3D
## The creatures of an autochess battle as real 3D models standing on the 3D battlefield (instead
## of one small rendered picture per creature pasted over it): one world, one light, real shadows
## on the floor, every creature animated every frame.
##
## The battle screen calls place() for every creature it wants on the field this frame (board,
## bench, fighters) and end_frame() afterwards: creatures not shown are hidden and stop
## animating; ones not shown for a while are freed. Models are built a few per frame (queue), so
## opening a battle never stalls; until a creature's model is ready the screen draws its picture.
##
## Movement: the model turns smoothly towards where it goes or what it attacks (heavy creatures
## turn slower), and its legs step at the rate that matches its ground speed (no sliding feet).

const BUILD_PER_FRAME := 2
const KEEP_S := 8.0                    # hidden models are freed after this long
const H_BASE := 1.25                   # height (m) of a creature of tier 0 on the board
const TIER_H := [1.0, 1.12, 1.25]

var actors := {}                       # key -> {root, model, ring, yaw, seen, h, u, dying, die_t}
var queue: Array = []                  # [key, u]
var frame := 0
var clock := 0.0
var ring_mesh: TorusMesh
var ring_mats := {}


static func key_of(u: Dictionary) -> String:
	return "%s|%s|%s|%d|%s" % [str(u.get("id", 0)), ",".join(u["species"]), str(u.get("umbra", false)),
		CreatureSprites.tier_of(u), ",".join(u.get("dna", []))]


static func role_of(u: Dictionary) -> String:
	return "ranged" if float(Game.unit_stats(u)["range"]) > 1.5 else "melee"


func _ready() -> void:
	ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = 0.62
	ring_mesh.outer_radius = 0.74
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 4
	for team in 2:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(UI.CYAN if team == 0 else UI.RED, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mats[team] = m


## Is this creature's model ready? (else it is queued)
func ready_for(u: Dictionary) -> bool:
	var key := key_of(u)
	if actors.has(key):
		return true
	for q: Array in queue:
		if q[0] == key:
			return false
	queue.append([key, u])
	return false


func model_of(u: Dictionary) -> CreatureModel:
	var a: Variant = actors.get(key_of(u))
	return null if a == null else (a as Dictionary)["model"]


## Put a creature on the field this frame. at: floor point; face: a floor point to turn to (or
## Vector3.INF to keep the current direction); speed: metres per second it is walking (0 = idle);
## aim: point its weapon aims at (INF = ahead). Returns false while its model is still being built.
func place(u: Dictionary, at: Vector3, face: Vector3, team: int, speed: float, aim := Vector3.INF, delta := 0.016, team_ring := true) -> bool:
	if not ready_for(u):
		return false
	var a: Dictionary = actors[key_of(u)]
	var root: Node3D = a["root"]
	var model: CreatureModel = a["model"]
	if not root.visible:
		root.visible = true
		model.process_mode = Node.PROCESS_MODE_INHERIT
	if int(a["seen"]) == -1:
		a["yaw"] = PI * 0.5 if team == 0 else -PI * 0.5     # first time: facing the other side
	a["seen"] = frame
	a["last"] = clock
	root.position = at
	(a["ring"] as MeshInstance3D).visible = team_ring
	(a["ring"] as MeshInstance3D).material_override = ring_mats[team]
	# turning: heavy (big) creatures turn slower
	if face != Vector3.INF:
		var d := face - at
		d.y = 0.0
		if d.length() > 0.05:
			var want := atan2(d.x, d.z)
			var rate := 7.0 / clampf(float(a["h"]) / H_BASE, 0.8, 1.6)
			a["yaw"] = lerp_angle(float(a["yaw"]), want, minf(1.0, delta * rate))
	root.rotation.y = float(a["yaw"])
	if bool(a["dying"]):
		return true
	# walking: the legs step at the speed of the ground under them
	if speed > 0.05:
		if model.state in ["idle", "walk", "run"]:
			if model.state == "idle":
				model.play("walk")
			var sc := root.scale.x * model.scale.x
			var stride := maxf(model.stride * sc, 0.02)
			model.step_speed = clampf(speed * 0.6 / (2.0 * stride), 0.4, 4.5)
	elif model.state in ["walk", "run"]:
		model.play("idle")
	model.aim_at = aim
	return true


## A one-off action: "attack", "hurt", "special"
func act(u: Dictionary, what: String) -> void:
	var a: Variant = actors.get(key_of(u))
	if a == null or bool((a as Dictionary)["dying"]):
		return
	var model: CreatureModel = (a as Dictionary)["model"]
	if what == "hurt" and model.state == "attack":
		return                           # an attack is played to the end
	model.play(what)


## Defeated: falls, then sinks into the ground and disappears (the screen keeps calling place())
func defeat(u: Dictionary) -> void:
	var a: Variant = actors.get(key_of(u))
	if a == null or bool((a as Dictionary)["dying"]):
		return
	var ad := a as Dictionary
	ad["dying"] = true
	ad["die_t"] = 0.0
	(ad["model"] as CreatureModel).play("defeat")
	(ad["ring"] as MeshInstance3D).visible = false


func is_gone(u: Dictionary) -> bool:
	var a: Variant = actors.get(key_of(u))
	return a != null and bool((a as Dictionary)["dying"]) and float((a as Dictionary)["die_t"]) > 2.2


## Back to normal (new round: the same creature fights again)
func revive(u: Dictionary) -> void:
	var a: Variant = actors.get(key_of(u))
	if a == null:
		return
	var ad := a as Dictionary
	ad["dying"] = false
	ad["die_t"] = 0.0
	(ad["model"] as CreatureModel).position.y = 0.0
	(ad["model"] as CreatureModel).play("idle")


func muzzle(u: Dictionary) -> Vector3:
	var m := model_of(u)
	return m.muzzle_global() if m else Vector3.ZERO


## Height of the creature's chest above the floor (for shots aimed at it, bars above it)
func chest(u: Dictionary) -> float:
	var a: Variant = actors.get(key_of(u))
	return float((a as Dictionary)["h"]) * 0.55 if a != null else 0.7


func top(u: Dictionary) -> float:
	var a: Variant = actors.get(key_of(u))
	return float((a as Dictionary)["h"]) * 1.05 if a != null else 1.4


func end_frame(delta: float) -> void:
	clock += delta
	for key in actors.keys():
		var a: Dictionary = actors[key]
		if bool(a["dying"]):
			a["die_t"] = float(a["die_t"]) + delta
			var model: CreatureModel = a["model"]
			# after the fall: sink into the ground
			var sink := smoothstep(1.1, 2.2, float(a["die_t"]))
			model.position.y = -float(a["h"]) * 0.9 * sink
		if int(a["seen"]) != frame:
			var root: Node3D = a["root"]
			if root.visible:
				root.visible = false
				(a["model"] as Node).process_mode = Node.PROCESS_MODE_DISABLED
			if clock - float(a["last"]) > KEEP_S:
				root.queue_free()
				actors.erase(key)
	frame += 1
	var built := 0
	while not queue.is_empty() and built < BUILD_PER_FRAME:
		var q: Array = queue.pop_front()
		_build(str(q[0]), q[1])
		built += 1


func _build(key: String, u: Dictionary) -> void:
	if actors.has(key):
		return
	var model := CreatureForge.build(u["species"], int(u.get("id", 0)), bool(u.get("umbra", false)),
		CreatureSprites.tier_of(u), AnimalTraits.dna_of(u), role_of(u))
	var root := Node3D.new()
	root.name = "Actor"
	add_child(root)
	root.add_child(model)
	# the same height for every creature of a tier (a tall thin one and a long low one look
	# equally important); the Umbra overlord is bigger
	var box := CreatureStage.bounds(model)
	var hgt := maxf(box.size.y, maxf(box.size.x, box.size.z) * 0.7)
	var want: float = H_BASE * float(TIER_H[CreatureSprites.tier_of(u)])
	if u.get("boss", false):
		want *= 1.8
	elif str(u.get("name", "")) == "Umbra Overlord":
		want *= 1.35
	var s := want / maxf(hgt, 0.2)
	model.scale = Vector3.ONE * s
	# centre the model's footprint on its tile
	model.position = Vector3(-box.get_center().x * s, 0.0, -box.get_center().z * s)
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.position.y = 0.06
	ring.scale = Vector3.ONE * clampf(maxf(box.size.x, box.size.z) * s * 0.75, 0.8, 1.35)
	ring.scale.y = 0.15
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	# shadows: only the bigger parts cast them (thin straps, rivets and gems don't need to)
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh != null and mi.get_aabb().size.length() * s < 0.45:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.visible = false
	model.process_mode = Node.PROCESS_MODE_DISABLED
	actors[key] = {"root": root, "model": model, "ring": ring, "yaw": PI * 0.5, "seen": -1, "last": clock,
		"h": want, "u": u, "dying": false, "die_t": 0.0}
