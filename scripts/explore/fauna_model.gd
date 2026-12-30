class_name FaunaModel
extends Resource
## One sculpted animal (Dec 23), made in advance by the sculpting tool and stored in art/fauna:
## its skin (one smooth mesh), its fur or feathers (only drawn near you), its see-through parts,
## the skeleton and how each bone moves.

var solid: ArrayMesh
var fur: ArrayMesh
var clear: ArrayMesh
var fur_mid: ArrayMesh               # the coat from some steps away: every second hair
var fur_far: ArrayMesh               # ... and from far away: every fourth, a little wider
## the three meshes packed together (a tenth of the size); unpacked while loading, off the main thread
@export var pack_size := 0
@export var pack := PackedByteArray():
	set(b):
		pack = b
		if not b.is_empty(): _unpack()
@export var cover := "fur"           # surface: fur, scales, hide, chitin, feather, slime, stone
@export var tile := 1.0
@export var bone_names := PackedStringArray()
@export var bone_parents := PackedInt32Array()
@export var bone_pos := PackedVector3Array()       # (in the body, not relative to the parent)
## swinging bones: [bone, axis, amount, speed, phase, mode] - see Fauna.animate
@export var osc: Array = []
## legs: [type, phase, stride, bones ...]
@export var gait: Array = []
@export var meta := {}
## the swinging bones sorted by the kind of movement (Fauna.animate), and every bone that moves
var groups: Array = []
var moving_bones := PackedInt32Array()


## Unpacks the three meshes. Each is [corners, normals, colours, kind + gloss, bones, weights,
## triangles, coarser versions, box]; the corners are handed to the shader a second time as the
## animal at rest, so that patterns and hairs stay in place while it moves.
func _unpack() -> void:
	if solid != null or pack_size <= 0: return
	var d: Dictionary = bytes_to_var(pack.decompress(pack_size, FileAccess.COMPRESSION_ZSTD))
	for k: String in d:
		var q: Array = d[k]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = q[0]
		arr[Mesh.ARRAY_NORMAL] = q[1]
		arr[Mesh.ARRAY_COLOR] = q[2]
		arr[Mesh.ARRAY_TEX_UV] = q[3]
		arr[Mesh.ARRAY_BONES] = q[4]
		arr[Mesh.ARRAY_WEIGHTS] = q[5]
		arr[Mesh.ARRAY_CUSTOM0] = (q[0] as PackedVector3Array).to_byte_array().to_float32_array()
		if not (q[6] as PackedInt32Array).is_empty(): arr[Mesh.ARRAY_INDEX] = q[6]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], q[7], Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		m.custom_aabb = q[8]
		m.set_meta("few", CreatureStage.sample(arr))
		set(k, m)
		if k == "fur":
			fur_mid = _thin(arr, q[8], 2, 1.35)
			fur_far = _thin(arr, q[8], 4, 1.8)
	if not Engine.is_editor_hint(): pack = PackedByteArray()


## (Dec 26) A coat is up to 23 000 locks of hair, and every one follows the bones: a herd of capybaras next to
## you was half a million points. From some steps away nobody can count them: only every second, further off
## every fourth lock, a little wider. (Dec 27: a lock has two or three pairs of points, it begins where v = 0.
## For a day it was taken for granted that all have three: points of different locks were joined, and from a
## few steps away the capybaras wore a blanket of big triangles.)
static func _thin(arr: Array, box: AABB, every: int, wide: float) -> ArrayMesh:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if v.size() < 3000: return null
	var locks := arr[Mesh.ARRAY_INDEX] != null
	var from := PackedInt32Array()               # where each lock (or hair: one triangle) begins
	if locks:
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		for i in range(0, v.size() - 1, 2):
			if uv[i].y < 0.002: from.append(i)
	else:
		for i in range(0, v.size() - 2, 3): from.append(i)
	var end := v.size()
	from.append(end)
	var chans: Array = []
	for ch: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		var a: Variant = arr[ch]
		chans.append([ch, a, len(a) / end, a.slice(0, 0)])
	var starts := PackedInt32Array()
	var at := 0
	for l in range(0, from.size() - 1, every):
		var a0 := from[l]
		var a1 := from[l + 1]
		starts.append(at)
		at += a1 - a0
		for c: Array in chans:
			var n: int = c[2]
			c[3].append_array(c[1].slice(a0 * n, a1 * n))
	starts.append(at)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for c: Array in chans: out[c[0]] = c[3]
	var w: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var k := (wide - 1.0) * 0.5
	for i in range(0, w.size() - 1, 2 if locks else 3):
		var d := (w[i + 1] - w[i]) * k
		w[i] -= d
		w[i + 1] += d
	if locks:
		var idx := PackedInt32Array()
		for l in starts.size() - 1:
			for i in range(starts[l], starts[l + 1] - 3, 2): idx.append_array(PackedInt32Array([i, i + 2, i + 1, i + 1, i + 2, i + 3]))
		out[Mesh.ARRAY_INDEX] = idx
	out[Mesh.ARRAY_VERTEX] = w
	out[Mesh.ARRAY_CUSTOM0] = w.to_byte_array().to_float32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.custom_aabb = box
	return m
