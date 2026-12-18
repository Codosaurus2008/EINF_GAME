class_name CreatureGear
extends RefCounted
## COSTUMES and weapons of a creature, built INTO its body by CreatureForge, so every piece is
## made for that body: armour shells are sampled from the creature's own body surface (its spine,
## girth, posture), headgear is fitted to its head, hanging parts swing with its movement.
##
## Every people (element) has its own costume (see the COSTUMES notes below): its own silhouette,
## layers (undersuit, armour, equipment), materials and colours, its own headgear and equipment.
## Hybrids: the MAIN element gives the costume's structure, the HEAD's element the headgear, and
## every other element adds a module of its own (ice studs, insulators, a forge seam, fungal
## caps, a pearl gauge, leaf straps, scrap patches, a prism) plus its colours in trims and glow.
##
## The weapon: on an articulated mount on the right shoulder, aiming at the target (CreatureModel
## turns it). Ranged creatures carry a gun of their weapon element, melee creatures without arms
## an articulated blade / hammer / spear arm. Melee creatures with arms fight with them.
##
## Weapon element: the creature's second element (hybrids visibly carry it), the main element for
## pure creatures; its glow comes from the third element when there is one.
##
## Sizes are relative to the chest radius, so a small creature has a small weapon.

const RANGED_NAMES := {"pebble": "Quarry mortar", "glacia": "Frost lance", "mycelia": "Spore mortar", "aquora": "Hydro harpoon",
	"verdis": "Thorn crossbow", "ferrum": "Rivet cannon", "voltara": "Coil rifle", "solara": "Prism emitter", "sun": "Prism emitter"}
const MELEE_NAMES := {"pebble": "Stone maul", "glacia": "Ice glaive", "mycelia": "Spore club", "aquora": "Trident",
	"verdis": "Thorn spear", "ferrum": "Forge hammer", "voltara": "Shock spear", "solara": "Sun blade", "sun": "Sun blade"}

var fo: CreatureForge
var m: CreatureModel
var rng: RandomNumberGenerator
var r := 0.3                 # chest radius (size of everything)
var strap: ShaderMaterial      # leather / fibre straps
var cloth: ShaderMaterial      # the undersuit / robe (second colour)
var trim: ShaderMaterial       # trim metal (accent)
var plate: ShaderMaterial      # main armour (dominant colour)
var plate2: ShaderMaterial     # second armour colour
var gem: ShaderMaterial        # energy (limited glow)
var cmats := {}
var wel := ""                # weapon element
var gel := ""                # glow element


static func weapon_element(els: Array) -> String:
	if els.size() >= 2:
		return str(els[1])
	return str(els[0]) if not els.is_empty() else "pebble"


static func weapon_name(els: Array, role: String) -> String:
	var e := weapon_element(els)
	return str((RANGED_NAMES if role == "ranged" else MELEE_NAMES).get(e, "Weapon"))


func build(forge: CreatureForge, role: String) -> void:
	fo = forge
	m = fo.m
	rng = fo.rng
	r = fo.sp_r(0.78)
	wel = weapon_element(fo.els)
	gel = str(fo.els[2]) if fo.els.size() >= 3 else (str(fo.els[1]) if fo.els.size() >= 2 else fo.dom)
	_palette()
	var arms_e := str(fo.owner.get("arms", ""))
	var has_arms := str(CreatureLook.kit(arms_e)["arms"]) != "" if arms_e != "" else false
	# the costume of the main element (its structure), the headgear of the head's element,
	# a module of every other element
	match fo.dom:
		"pebble": _c_pebble()
		"glacia": _c_glacia()
		"mycelia": _c_mycelia()
		"aquora": _c_aquora()
		"verdis": _c_verdis()
		"ferrum": _c_ferrum()
		"voltara": _c_voltara()
		_: _c_solara()
	if m.head != null:
		match str(fo.owner.get("head", fo.dom)):
			"pebble": _h_goggles()
			"glacia": _h_tiara()
			"mycelia": _h_mask()
			"aquora": _h_dome()
			"verdis": _h_crown()
			"ferrum": _h_crest()
			"voltara": _h_antennae()
			_: _h_sunburst()
	for e: String in fo.els:
		if e != fo.dom:
			_module(e)
	if role == "ranged":
		_mount_ranged()
	elif role == "melee" and not has_arms:
		_mount_melee()
	elif role == "melee":
		_gauntlets()


# ================================================================== colours and materials
## The costume colours of each people: plate (dominant), plate2 (second armour), cloth
## (undersuit / robe), trim (accent metal), patina
const COSTUME := {
	"pebble": {"plate": Color("#b4572a"), "plate2": Color("#6f7d70"), "cloth": Color("#4a3424"), "trim": Color("#d2a95a"), "patina": Color("#4f8f6a"), "strap": Color("#2e2218")},
	"glacia": {"plate": Color("#e4f6ff"), "plate2": Color("#8fd4f4"), "cloth": Color("#1f2c66"), "trim": Color("#eef4fa"), "patina": Color("#ffffff"), "strap": Color("#32408a")},
	"mycelia": {"plate": Color("#f2dcb4"), "plate2": Color("#d0609c"), "cloth": Color("#552668"), "trim": Color("#8a5a3a"), "patina": Color("#4f9a78"), "strap": Color("#3a2a20")},
	"aquora": {"plate": Color("#f0f6f2"), "plate2": Color("#ff7f5c"), "cloth": Color("#0e5868"), "trim": Color("#d6ae5e"), "patina": Color("#3fa890"), "strap": Color("#0a3440")},
	"verdis": {"plate": Color("#6e4524"), "plate2": Color("#56a02c"), "cloth": Color("#26361a"), "trim": Color("#b8401e"), "patina": Color("#6a9a50"), "strap": Color("#4a2e16")},
	"ferrum": {"plate": Color("#3c404c"), "plate2": Color("#62666f"), "cloth": Color("#6e1f16"), "trim": Color("#c08844"), "patina": Color("#8a3a1a"), "strap": Color("#2a1410")},
	"voltara": {"plate": Color("#f2eee2"), "plate2": Color("#cc7a3c"), "cloth": Color("#1a1c4c"), "trim": Color("#d8925a"), "patina": Color("#3fa8a0"), "strap": Color("#101230")},
	"solara": {"plate": Color("#fff6e0"), "plate2": Color("#eab642"), "cloth": Color("#4f9ee6"), "trim": Color("#f2d27a"), "patina": Color("#ffffff"), "strap": Color("#8a5a28")},
	"sun": {"plate": Color("#ffe0a0"), "plate2": Color("#ff8a2a"), "cloth": Color("#8a1a0a"), "trim": Color("#ffd24a"), "patina": Color("#ffffff"), "strap": Color("#5a1a08")},
}


func _cc(e: String, key: String) -> Color:
	var c: Color = COSTUME.get(e, COSTUME["pebble"])[key]
	if fo.umbra:
		c = c.lerp(CreatureLook.UMBRA_SKIN, 0.5)
	return c


## A metal of the costume (cel-shaded metal with patina and an outline), cached per colour
func _metal_m(col: Color, pat: Color, rough := 0.35) -> ShaderMaterial:
	var key := "m|" + col.to_html() + pat.to_html() + "%.2f" % rough
	if not cmats.has(key):
		var mm := CreatureLook.mat("metal", {"base": col, "patina": pat, "rough": rough, "patina_amount": 0.3})
		mm.next_pass = CreatureLook.mat("outline", {"color": col.darkened(0.85), "width": fo.ow * 0.8})
		cmats[key] = mm
		m.skin_mats.append(mm)
	return cmats[key]


## An organic / fabric surface of the costume (the creatures' skin shader: pattern, rim light)
func _skin_m(col: Color, pattern_e: String, kind := "skin") -> ShaderMaterial:
	var key := "s|" + col.to_html() + pattern_e + kind
	if not cmats.has(key):
		var sm := CreatureLook.part(col, col.lightened(0.22), pattern_e, fo.umbra, rng, kind, fo.ow * 0.8)
		cmats[key] = sm
		m.skin_mats.append(sm)
	return cmats[key]


func _palette() -> void:
	var d := fo.dom
	var acc := fo.accent if fo.accent != "" else d
	cloth = _skin_m(_cc(d, "cloth"), d)
	cloth.set_shader_parameter("rough", 0.9)
	strap = _skin_m(_cc(d, "strap"), d)
	strap.set_shader_parameter("rough", 0.85)
	# the trim comes from the second element in a hybrid: its colour runs through the costume
	trim = _metal_m(_cc(acc, "trim"), _cc(acc, "patina"), 0.28)
	match d:
		"glacia":
			plate = _skin_m(_cc(d, "plate"), d, "skin_clear")
			plate2 = _skin_m(_cc(d, "plate2"), d, "skin_clear")
		"mycelia", "verdis":
			plate = _skin_m(_cc(d, "plate"), d)
			plate2 = _skin_m(_cc(d, "plate2"), d)
		_:
			plate = _metal_m(_cc(d, "plate"), _cc(d, "patina"), 0.4 if d == "pebble" else 0.3)
			plate2 = _metal_m(_cc(d, "plate2"), _cc(d, "patina"), 0.35)
	gem = fo._glow(gel, 2.4, 0.4, 0.6 if gel == "voltara" else 0.0, 1.0)


# ================================================================== shape helpers
## Basis with the given x and y directions (made orthonormal), scaled
func _bas(x: Vector3, y: Vector3, s := Vector3.ONE) -> Basis:
	var yy := y.normalized()
	var xx := (x - yy * x.dot(yy)).normalized()
	if xx.length() < 0.001:
		xx = yy.cross(Vector3.FORWARD).normalized()
	var zz := xx.cross(yy).normalized()
	return Basis(xx * s.x, yy * s.y, zz * s.z)


## A point on the body surface (model space) at spine position tt, angle a around the spine
## (0 = right side, PI/2 = top, PI = left side, -PI/2 = belly), grown outward by `grow`
func _surf(tt: float, a: float, grow := 1.04) -> Vector3:
	var c: Vector3 = fo.sp(tt)
	var rr: float = fo.sp_r(tt) * grow
	var wide := 1.0 + float(fo.f["square"]) * 0.2
	return c + Vector3.RIGHT * cos(a) * rr * wide + fo.sp_up * sin(a) * rr * 0.9


func _out(tt: float, a: float) -> Vector3:
	return (_surf(tt, a, 1.0) - fo.sp(tt)).normalized()


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	return fo._mesh(parent, mesh, mat, xf)


## An armour shell lying ON the body: the patch of body surface between spine positions tt0..tt1
## and angles a0..a1, lifted by `grow` and `th` thick (relative to the body radius), with rounded
## rims. dip: the lower edge hangs lower in the middle (shaped plates). Body-space mesh.
func _shell(parent: Node3D, tt0: float, tt1: float, a0: float, a1: float, grow: float, th: float, mat: Material, nt := 6, na := 10, dip := 0.0) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var inner: Array = []
	var outer: Array = []
	var nrm_o: Array = []
	for i in nt + 1:
		var u := float(i) / nt
		for j in na + 1:
			var v := float(j) / na
			var tt := lerpf(tt0, tt1, u) - dip * sin(v * PI) * (1.0 - u)
			var a := lerpf(a0, a1, v)
			var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var k := 0.35 + 0.65 * clampf(edge * 5.0, 0.0, 1.0)
			inner.append(fo.L(_surf(tt, a, grow)))
			outer.append(fo.L(_surf(tt, a, grow + th * k)))
			nrm_o.append(_out(tt, a))
	var row := na + 1
	# outer and inner surface
	for i in nt:
		for j in na:
			var q := [i * row + j, i * row + j + 1, (i + 1) * row + j, (i + 1) * row + j + 1]
			_quad(verts, norms, uvs, idx, outer[q[0]], outer[q[1]], outer[q[2]], outer[q[3]], nrm_o[q[0]], nrm_o[q[1]], nrm_o[q[2]], nrm_o[q[3]])
			_quad(verts, norms, uvs, idx, inner[q[0]], inner[q[1]], inner[q[2]], inner[q[3]], -nrm_o[q[0]], -nrm_o[q[1]], -nrm_o[q[2]], -nrm_o[q[3]])
	# the rims
	var rims: Array = []
	for j in na:
		rims.append([j, j + 1])
		rims.append([nt * row + j, nt * row + j + 1])
	for i in nt:
		rims.append([i * row, (i + 1) * row])
		rims.append([i * row + na, (i + 1) * row + na])
	var mid: Vector3 = (outer[0] + outer[outer.size() - 1] + outer[na] + outer[nt * row]) * 0.25
	for e: Array in rims:
		var a_i: Vector3 = inner[e[0]]
		var b_i: Vector3 = inner[e[1]]
		var a_o: Vector3 = outer[e[0]]
		var b_o: Vector3 = outer[e[1]]
		var side := ((a_o + b_o) * 0.5 - mid)
		var n0: Vector3 = nrm_o[e[0]]
		var n_r: Vector3 = (side - n0 * side.dot(n0)).normalized()
		_quad(verts, norms, uvs, idx, a_i, b_i, a_o, b_o, n_r, n_r, n_r, n_r)
	return _mesh(parent, CMesh._arrays(verts, norms, uvs, idx), mat)


## Two triangles (a b c, b d c) of a quad a b / c d, turned so that their front faces outward
## (`n*` are the outward normals). Godot: the corners of a front face run clockwise seen from outside.
func _quad(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	for tri: Array in [[a, b, c, na, nb, nc], [b, d, c, nb, nd, nc]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		var n_avg: Vector3 = tri[3] + tri[4] + tri[5]
		var base := verts.size()
		verts.append_array(PackedVector3Array([p0, p1, p2]))
		norms.append_array(PackedVector3Array([tri[3], tri[4], tri[5]]))
		uvs.append_array(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]))
		if (p1 - p0).cross(p2 - p0).dot(n_avg) < 0.0:
			idx.append_array(PackedInt32Array([base, base + 1, base + 2]))
		else:
			idx.append_array(PackedInt32Array([base, base + 2, base + 1]))


## A band all the way round the body at tt (belt, collar), w wide (in spine units)
func _band(tt: float, w: float, grow: float, th: float, mat: Material) -> void:
	_shell(m.body, tt - w, tt + w, -PI, PI, grow, th, mat, 1, 20)


## A tube along the body surface: through spine positions / angles pts = [[tt, a], ...]
func _surface_tube(pts: Array, grow: float, rad: float, mat: Material, sides := 6) -> void:
	var path: Array = []
	var radii: Array = []
	for p: Array in pts:
		path.append(fo.L(_surf(float(p[0]), float(p[1]), grow)))
		radii.append(Vector2(rad, rad))
	_mesh(m.body, CMesh.tube(path, radii, sides, 0.3), mat)


## Rivets / studs along a line of surface points
func _rivets(pts: Array, rr: float, mat: Material) -> void:
	for p: Array in pts:
		_mesh(m.body, CMesh.ball(rr, 6, 4), mat, Transform3D(Basis(), fo.L(_surf(float(p[0]), float(p[1]), float(p[2])))))


## Something hanging and swinging (a ribbon, cord, chain, a tool on a strap): a chain of pivots
## from `base` (body space) hanging down, registered with the creature's swaying chains
func _hang(base: Vector3, length: float, w: float, segs: int, mat: Material, ribbon := true, end_mesh: Mesh = null, end_mat: Material = null, amp := 0.12) -> void:
	var nodes: Array = []
	var rests: Array = []
	var parent: Node3D = m.body
	var seg := length / segs
	var pos := base
	for i in segs:
		var n := fo._node(parent, pos, Basis(Vector3.RIGHT, PI) if i == 0 else Basis())
		var ww := w * (1.0 - float(i) / segs * 0.25)
		if ribbon:
			_mesh(n, CMesh.box(Vector3(ww, seg * 1.02, ww * 0.12)), mat, Transform3D(Basis(), Vector3(0, seg * 0.5, 0)))
		else:
			_mesh(n, CMesh.limb(Vector3.ZERO, Vector3(0, seg, 0), ww * 0.5, ww * 0.45, Vector3.ZERO, 0.0, 6), mat)
		nodes.append(n)
		rests.append(n.basis)
		parent = n
		pos = Vector3(0, seg, 0)
	if end_mesh != null:
		var tip := fo._node(parent, Vector3(0, seg, 0))
		_mesh(tip, end_mesh, end_mat if end_mat != null else mat)
	m.chains.append({"nodes": nodes, "rest": rests, "amp": amp, "walk_amp": amp * 2.0, "speed": 1.7 + rng.randf() * 0.6, "lag": 0.55,
		"axis": Vector3.FORWARD, "phase": base.x * 5.0 + base.z * 2.0, "droop": 0.0})


## The plain undersuit / robe: a fabric layer over the middle of the body
func _undersuit(tt0: float, tt1: float, a0: float, a1: float) -> void:
	_shell(m.body, tt0, tt1, a0, a1, 1.015, 0.035, cloth, 6, 14)


# ================================================================== COSTUMES
## PEBBLE - Scrappers: a leather vest under a patchwork of bolted salvage plates (rust and
## gunmetal), a chain across the body, a scrap crate slung on the right flank with an exhaust
## stack and a wrench dangling from it
func _c_pebble() -> void:
	_undersuit(0.34, 0.8, -0.45, PI + 0.45)
	var patches := [[0.62, 0.78, 0.9, 1.7], [0.48, 0.64, 1.5, 2.4], [0.66, 0.84, 2.0, 2.9], [0.4, 0.55, 0.3, 1.0], [0.7, 0.86, 0.1, 0.8]]
	for i in patches.size():
		var pa: Array = patches[i]
		var j := rng.randf_range(-0.03, 0.03)
		_shell(m.body, float(pa[0]) + j, float(pa[1]) + j, float(pa[2]), float(pa[3]), 1.05 + i * 0.012, 0.07, plate if i % 2 == 0 else plate2, 3, 5)
		_rivets([[float(pa[0]) + j + 0.015, float(pa[2]) + 0.12, 1.13 + i * 0.012], [float(pa[0]) + j + 0.015, float(pa[3]) - 0.12, 1.13 + i * 0.012],
			[float(pa[1]) + j - 0.015, float(pa[2]) + 0.12, 1.13 + i * 0.012], [float(pa[1]) + j - 0.015, float(pa[3]) - 0.12, 1.13 + i * 0.012]], r * 0.03, trim)
	# a chain across the body, link by link
	for k in 13:
		var u := float(k) / 12.0
		var tt := lerpf(0.86, 0.36, u)
		var a := lerpf(PI * 1.08, -0.25, u)
		var p := _surf(tt, a, 1.1)
		var o := _out(tt, a)
		var along := (_surf(tt - 0.04, a - 0.11, 1.1) - p).normalized()
		_mesh(m.body, CMesh.ring(r * 0.035, r * 0.06, 10), trim, Transform3D(_bas(o if k % 2 == 0 else along.cross(o), along, Vector3(1.0, 1.6, 1.0)), fo.L(p)))
	# the scrap crate on the right flank: strapped on, a lid, a gauge, an exhaust stack
	var cp := _surf(0.5, -0.15, 1.32)
	var co := _out(0.5, -0.15)
	var cb := _bas(fo.sp_dir, co)
	var cs := Vector3(r * 0.55, r * 0.5, r * 0.75)
	_mesh(m.body, CMesh.box(Vector3(cs.z, cs.y, cs.x)), plate2, Transform3D(cb, fo.L(cp)))
	_mesh(m.body, CMesh.box(Vector3(cs.z * 1.06, cs.y * 0.18, cs.x * 1.08)), plate, Transform3D(cb, fo.L(cp + co * cs.y * 0.55)))
	for sy: float in [-0.3, 0.3]:
		_shell(m.body, 0.5 + sy * 0.3 - 0.02, 0.5 + sy * 0.3 + 0.02, -0.7, 0.4, 1.02, 0.04, strap, 1, 6)
	_mesh(m.body, CMesh.cyl(r * 0.1, r * 0.1, r * 0.05, 14), trim, Transform3D(_bas(fo.sp_dir, Vector3.RIGHT), fo.L(cp + Vector3.RIGHT * cs.x * 0.55)))
	_mesh(m.body, CMesh.cyl(r * 0.075, r * 0.075, r * 0.055, 14), fo._glow("pebble", 1.0, 0.1, 0.0, 1.0, Color("#f0e0b0")), Transform3D(_bas(fo.sp_dir, Vector3.RIGHT), fo.L(cp + Vector3.RIGHT * cs.x * 0.57)))
	var ex0 := cp + co * cs.y * 0.6 - fo.sp_dir * cs.z * 0.3
	_mesh(m.body, CMesh.limb(fo.L(ex0), fo.L(ex0 + co * r * 0.55 + fo.sp_up * r * 0.25 - fo.sp_dir * r * 0.1), r * 0.06, r * 0.055, Vector3.ZERO, 0.0, 8), trim)
	_mesh(m.body, CMesh.cyl(r * 0.09, r * 0.07, r * 0.08, 10), plate, Transform3D(_bas(fo.sp_dir, co), fo.L(ex0 + co * r * 0.58 + fo.sp_up * r * 0.26 - fo.sp_dir * r * 0.1)))
	# a wrench dangling from the crate on a cord
	var wrench := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(CMesh.box(Vector3(r * 0.05, r * 0.35, r * 0.03)), 0, Transform3D(Basis(), Vector3(0, r * 0.17, 0)))
	st.append_from(CMesh.ring(r * 0.03, r * 0.07, 10), 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, r * 0.37, 0)))
	wrench = st.commit()
	_hang(fo.L(cp + fo.sp_dir * cs.z * 0.45 - co * cs.y * 0.3), r * 0.35, r * 0.03, 2, strap, false, wrench, trim, 0.2)


## GLACIA - Frostlings: a navy thermal suit, a high collar of crystal spikes, a cape of layered
## translucent ice plates down both flanks, glowing frost conduits along the back
func _c_glacia() -> void:
	_undersuit(0.28, 0.88, -0.6, PI + 0.6)
	# the crystal collar
	var n := 9
	for k in n:
		var a := lerpf(-0.25, PI + 0.25, float(k) / (n - 1))
		var p := _surf(0.92, a, 1.0)
		var o := _out(0.92, a)
		var dir := (o * 0.8 + fo.sp_dir * 0.5 + fo.sp_up * 0.2).normalized()
		var ln := r * (0.45 + 0.35 * sin(float(k) / (n - 1) * PI))
		_mesh(m.body, CMesh.crystal(ln, r * 0.07, 5), plate, Transform3D(_bas(o.cross(dir), dir), fo.L(p)))
	_band(0.9, 0.025, 1.04, 0.06, trim)
	# the ice cape: three layers per side, each further out and further back
	for side: float in [-1.0, 1.0]:
		for layer in 3:
			var a0 := PI * 0.5 + side * (0.25 + layer * 0.25)
			var a1 := PI * 0.5 + side * (1.15 + layer * 0.22)
			var lo := minf(a0, a1)
			var hi := maxf(a0, a1)
			_shell(m.body, 0.5 - layer * 0.08, 0.84 - layer * 0.04, lo, hi, 1.06 + layer * 0.05, 0.06, plate if layer % 2 == 0 else plate2, 5, 6, 0.06)
	# frost conduits along the back
	for side2: float in [-1.0, 1.0]:
		var pts: Array = []
		for k2 in 7:
			pts.append([lerpf(0.2, 0.86, float(k2) / 6.0), PI * 0.5 + side2 * 0.42])
		_surface_tube(pts, 1.12, r * 0.035, gem)
	_band(0.3, 0.03, 1.03, 0.05, trim)


## MYCELIA - Sporekin: a plum robe under a shingled cloak of fungal caps (glowing gills under
## some), glowing mycelium threads looping over it, spore pods hanging from the belt
func _c_mycelia() -> void:
	_undersuit(0.22, 0.84, -0.7, PI + 0.7)
	var rows := 4
	for i in rows:
		var tt := lerpf(0.8, 0.38, float(i) / (rows - 1))
		var cols := 5 - (i % 2)
		for j in cols:
			var a := PI * 0.5 + lerpf(-1.25, 1.25, (float(j) + (0.5 if i % 2 == 1 else 0.0)) / maxf(1.0, cols - (0 if i % 2 == 1 else 1)))
			var p := _surf(tt, a, 1.08)
			var o := _out(tt, a)
			var cr := r * (0.32 + rng.randf() * 0.08)
			var b := _bas(fo.sp_dir.cross(o), (o * 0.85 - fo.sp_dir * 0.35).normalized())
			_mesh(m.body, CMesh.cyl(cr * 0.25, cr, cr * 0.4, 12), plate if (i + j) % 3 != 0 else plate2, Transform3D(b, fo.L(p)))
			if (i + j) % 2 == 0:
				_mesh(m.body, CMesh.ring(cr * 0.6, cr * 0.85, 14), gem, Transform3D(b, fo.L(p - o * cr * 0.18)))
	# glowing mycelium threads
	for k in 3:
		var a0 := PI * 0.5 + rng.randf_range(-1.0, 1.0)
		var pts: Array = []
		for k2 in 6:
			pts.append([lerpf(0.3, 0.85, float(k2) / 5.0), a0 + sin(float(k2) * 1.3 + k) * 0.35])
		_surface_tube(pts, 1.2, r * 0.018, gem, 5)
	_band(0.3, 0.035, 1.04, 0.05, strap)
	# spore pods on cords from the belt
	for k3 in 3:
		var bp := _surf(0.3, PI * (0.85 + k3 * 0.12), 1.12)
		_hang(fo.L(bp), r * 0.22, r * 0.03, 2, strap, false, CMesh.ball(r * 0.12, 10, 6), plate2, 0.15)


## AQUORA - Tidefolk: a sleek teal pressure suit, pearl scale rows on the flanks, twin
## brass-capped pressure tanks on the back and a breathing hose to the head
func _c_aquora() -> void:
	_undersuit(0.18, 0.9, -0.75, PI + 0.75)
	# pearl scales: overlapping rows on both flanks
	for side: float in [-1.0, 1.0]:
		for i in 5:
			var tt := lerpf(0.36, 0.76, float(i) / 4.0)
			for j in 3:
				var a := PI * 0.5 + side * (0.85 + j * 0.28)
				var lo := minf(a - side * 0.16, a + side * 0.16)
				var hi := maxf(a - side * 0.16, a + side * 0.16)
				_shell(m.body, tt - 0.05, tt + 0.045, lo, hi, 1.05 + i * 0.006, 0.035, plate, 2, 3, 0.02)
	# the twin tanks
	for side2: float in [-1.0, 1.0]:
		var a2 := PI * 0.5 + side2 * 0.45
		var p0 := _surf(0.42, a2, 1.18)
		var p1 := _surf(0.74, a2, 1.18)
		var mid := (p0 + p1) * 0.5
		var ax := (p1 - p0)
		var tr := r * 0.17
		_mesh(m.body, CMesh.cyl(tr, tr, ax.length(), 12), trim, Transform3D(_bas(Vector3.RIGHT, ax), fo.L(mid)))
		for e: Vector3 in [p0, p1]:
			_mesh(m.body, CMesh.ball(tr, 12, 8), trim, Transform3D(Basis(), fo.L(e)))
		_mesh(m.body, CMesh.ring(tr * 0.95, tr * 1.2, 14), plate2, Transform3D(_bas(Vector3.RIGHT, ax), fo.L(mid)))
	# the straps holding the tanks
	for tt2: float in [0.48, 0.68]:
		_shell(m.body, tt2 - 0.02, tt2 + 0.02, -0.4, PI + 0.4, 1.04, 0.04, strap, 1, 12)
	# the breathing hose from the right tank up to the head
	if m.head != null:
		var hp := m.head.position
		var t0 := fo.L(_surf(0.76, PI * 0.5 - 0.45, 1.25))
		var hose := CMesh.curve(t0, hp + Vector3(fo.head_s * 0.45, -fo.head_s * 0.2, 0), Vector3(r * 0.4, r * 0.35, 0), 8)
		var radii: Array = []
		for k in hose.size():
			radii.append(Vector2(r * 0.045, r * 0.045))
		_mesh(m.body, CMesh.tube(hose, radii, 6), plate2)
	# fin guards on the shoulders
	for side3: float in [-1.0, 1.0]:
		var a3 := PI * 0.5 + side3 * 1.2
		_shell(m.body, 0.78, 0.92, minf(a3, a3 + side3 * 0.5), maxf(a3, a3 + side3 * 0.5), 1.08, 0.05, plate2, 3, 4)


## VERDIS - Thornbacks: lamellar armour of bark and leaf plates, thorn pauldrons, a root
## bandolier with glowing seed pods, a quiver of thorn bolts on the left hip
func _c_verdis() -> void:
	_undersuit(0.28, 0.82, -0.55, PI + 0.55)
	for i in 4:
		var tt := lerpf(0.8, 0.44, float(i) / 3.0)
		var cols := 7
		for j in cols:
			var a := PI * 0.5 + lerpf(-1.35, 1.35, float(j) / (cols - 1)) + (0.1 if i % 2 == 1 else 0.0)
			_shell(m.body, tt - 0.075, tt + 0.03, a - 0.2, a + 0.2, 1.05 + i * 0.01, 0.05, plate if (i + j) % 2 == 0 else plate2, 3, 3, 0.04)
	# thorn pauldrons
	for side: float in [-1.0, 1.0]:
		var a2 := PI * 0.5 + side * 1.05
		for k in 4:
			var p := _surf(0.8 + (k - 1.5) * 0.04, a2 + side * (k % 2) * 0.15, 1.12)
			var o := _out(0.8, a2)
			_mesh(m.body, CMesh.horn(fo.L(p), fo.L(p + (o + fo.sp_up * 0.5).normalized() * r * (0.35 + 0.1 * k)), r * 0.05), trim)
	# root bandolier with seed pods
	var pts: Array = []
	for k2 in 9:
		var u := float(k2) / 8.0
		pts.append([lerpf(0.84, 0.38, u), lerpf(PI * 1.06, -0.2, u)])
	_surface_tube(pts, 1.12, r * 0.05, strap)
	for k3 in [2, 4, 6]:
		var pp: Array = pts[k3]
		_mesh(m.body, CMesh.ball(r * 0.07, 10, 6), gem, Transform3D(Basis(), fo.L(_surf(float(pp[0]), float(pp[1]), 1.2))))
	# quiver of thorn bolts
	var qp := _surf(0.34, PI * 0.95, 1.3)
	var qd := (fo.sp_up * 0.6 - fo.sp_dir * 0.8).normalized()
	_mesh(m.body, CMesh.cyl(r * 0.12, r * 0.1, r * 0.7, 10), fo._role("limb"), Transform3D(_bas(Vector3.RIGHT, qd), fo.L(qp)))
	for k4 in 4:
		var off := Vector3.RIGHT * (k4 % 2 - 0.5) * r * 0.08 + fo.sp_dir * (k4 / 2 - 0.5) * r * 0.08
		_mesh(m.body, CMesh.horn(fo.L(qp + qd * r * 0.3 + off), fo.L(qp + qd * r * 0.62 + off), r * 0.025), plate2)


## FERRUM - Forgeborn: a segmented gunmetal cuirass with brass rivet rows, massive stacked
## pauldrons, a glowing furnace grille in the chest and cooling pipes
func _c_ferrum() -> void:
	_undersuit(0.25, 0.9, -0.7, PI + 0.7)
	for i in 3:
		var tt0 := 0.5 + i * 0.11
		_shell(m.body, tt0, tt0 + 0.16, -0.55, PI + 0.55, 1.06 + i * 0.03, 0.1, plate, 4, 16)
		var rv: Array = []
		for k in 9:
			rv.append([tt0 + 0.02, lerpf(-0.4, PI + 0.4, float(k) / 8.0), 1.17 + i * 0.03])
		_rivets(rv, r * 0.03, trim)
	# the pauldrons: three thick plates stacked on each shoulder
	for side: float in [-1.0, 1.0]:
		var a := PI * 0.5 + side * 1.0
		for k2 in 3:
			var lo := minf(a - side * 0.1, a + side * (0.9 + k2 * 0.1))
			var hi := maxf(a - side * 0.1, a + side * (0.9 + k2 * 0.1))
			_shell(m.body, 0.72 + k2 * 0.04, 0.94 - k2 * 0.02, lo, hi, 1.2 - k2 * 0.05, 0.12, plate2 if k2 == 1 else plate, 4, 6)
	# the furnace grille low on the chest
	var fp := _surf(0.7, -PI * 0.5 + 0.15, 1.18)
	var fo_n := _out(0.7, -PI * 0.5 + 0.15)
	_mesh(m.body, CMesh.box(Vector3(r * 0.55, r * 0.07, r * 0.4)), fo._glow("ferrum", 3.0, 0.5), Transform3D(_bas(Vector3.RIGHT, fo_n), fo.L(fp)))
	for k3 in 4:
		_mesh(m.body, CMesh.box(Vector3(r * 0.04, r * 0.1, r * 0.42)), trim, Transform3D(_bas(Vector3.RIGHT, fo_n), fo.L(fp + Vector3.RIGHT * (k3 - 1.5) * r * 0.13 + fo_n * r * 0.02)))
	# cooling pipes from the back around to the chest
	for side2: float in [-1.0, 1.0]:
		var pts: Array = []
		for k4 in 6:
			pts.append([0.6 + k4 * 0.04, PI * 0.5 + side2 * (0.4 + k4 * 0.32)])
		_surface_tube(pts, 1.22, r * 0.05, trim)


## VOLTARA - Arcwings: a light insulated suit, copper conductor rails on white ceramic
## insulators, glowing capacitor cells on the flanks, tall conductor fins at the shoulders
func _c_voltara() -> void:
	_undersuit(0.25, 0.88, -0.6, PI + 0.6)
	for side: float in [-1.0, 1.0]:
		var a := PI * 0.5 + side * 0.75
		var pts: Array = []
		for k in 8:
			pts.append([lerpf(0.22, 0.9, float(k) / 7.0), a])
		_surface_tube(pts, 1.13, r * 0.03, plate2)
		for k2 in 5:
			var tt := lerpf(0.3, 0.82, float(k2) / 4.0)
			_mesh(m.body, CMesh.cyl(r * 0.07, r * 0.07, r * 0.05, 12), plate, Transform3D(_bas(Vector3.RIGHT, fo.sp_dir), fo.L(_surf(tt, a, 1.13))))
		# a capacitor cell on the flank
		var cp := _surf(0.52, PI * 0.5 + side * 1.45, 1.2)
		var up := (fo.sp_up * 0.7 + _out(0.52, PI * 0.5 + side * 1.45) * 0.3).normalized()
		_mesh(m.body, CMesh.cyl(r * 0.13, r * 0.13, r * 0.42, 12), plate, Transform3D(_bas(Vector3.RIGHT, up), fo.L(cp)))
		for k3 in 3:
			_mesh(m.body, CMesh.ring(r * 0.125, r * 0.155, 14), gem if k3 == 1 else plate2, Transform3D(_bas(Vector3.RIGHT, up), fo.L(cp + up * (k3 - 1) * r * 0.13)))
		_mesh(m.body, CMesh.cyl(r * 0.05, r * 0.09, r * 0.08, 10), plate2, Transform3D(_bas(Vector3.RIGHT, up), fo.L(cp + up * r * 0.25)))
		# conductor fins
		for k4 in 3:
			var fp := _surf(0.82 - k4 * 0.06, PI * 0.5 + side * 1.0, 1.08)
			var fd := (_out(0.82, PI * 0.5 + side * 1.0) * 0.5 + fo.sp_up * 0.8 - fo.sp_dir * 0.3).normalized()
			# (a thin blade: its length along fd, its width along the spine)
			_mesh(m.body, CMesh.plate(r * 0.14, r * (0.7 - k4 * 0.15), r * 0.03, 0.0, 0.9), plate2, Transform3D(_bas(fo.sp_dir, fd.cross(fo.sp_dir)), fo.L(fp + fd * r * (0.35 - k4 * 0.07))))
	_band(0.3, 0.025, 1.04, 0.04, plate2)


## SOLARA - Lumen: an ivory-and-gold breastplate with prism lenses in gold settings, sun-ray fan
## pauldrons, long glowing light ribbons swaying from the shoulders
func _c_solara() -> void:
	_undersuit(0.25, 0.86, -0.6, PI + 0.6)
	_shell(m.body, 0.62, 0.92, -PI * 0.5 - 0.95, -PI * 0.5 + 0.95, 1.05, 0.09, plate, 5, 10, 0.05)
	_shell(m.body, 0.6, 0.93, -PI * 0.5 - 1.0, -PI * 0.5 - 0.8, 1.1, 0.06, plate2, 4, 2)
	_shell(m.body, 0.6, 0.93, -PI * 0.5 + 0.8, -PI * 0.5 + 1.0, 1.1, 0.06, plate2, 4, 2)
	_shell(m.body, 0.55, 0.88, PI * 0.5 - 0.8, PI * 0.5 + 0.8, 1.05, 0.07, plate, 4, 8)
	for k in 2:
		var a := -PI * 0.5 + (k - 0.5) * 0.7
		var lp := _surf(0.8, a, 1.16)
		var o := _out(0.8, a)
		_mesh(m.body, CMesh.ring(r * 0.09, r * 0.13, 16), plate2, Transform3D(_bas(Vector3.RIGHT, o), fo.L(lp)))
		_mesh(m.body, CMesh.crystal(r * 0.18, r * 0.08, 6), gem, Transform3D(_bas(Vector3.RIGHT, o), fo.L(lp - o * r * 0.04)))
	for side: float in [-1.0, 1.0]:
		var a2 := PI * 0.5 + side * 1.1
		var base := _surf(0.82, a2, 1.1)
		var o2 := _out(0.82, a2)
		for k2 in 5:
			var fan := lerpf(-0.9, 0.9, float(k2) / 4.0)
			var dir := (o2 * 0.7 + fo.sp_dir * sin(fan) * 0.7 + fo.sp_up * cos(fan) * 0.4).normalized()
			_mesh(m.body, CMesh.cyl(r * 0.02, r * 0.045, r * (0.45 + 0.15 * cos(fan)), 6), plate2 if k2 % 2 == 0 else plate,
				CMesh.along(fo.L(base + dir * r * (0.25 + 0.07 * cos(fan))), dir))
		# light ribbons from the shoulder blades
		_hang(fo.L(_surf(0.86, PI * 0.5 + side * 0.6, 1.12)), r * 1.3, r * 0.13, 5, fo._glow(gel, 1.2, 0.3, 0.0, 0.5, Color(_cc("solara", "trim"))), true, null, null, 0.16)
	_band(0.32, 0.03, 1.04, 0.05, plate2)


# ================================================================== HEADGEAR
## Pebble: welding goggles with amber lenses on a strap around the head, a little antenna
func _h_goggles() -> void:
	var hs := fo.head_s
	var h := m.head
	var tm := _metal_m(_cc("pebble", "trim"), _cc("pebble", "patina"), 0.3)
	for sx: float in [-1.0, 1.0]:
		var p := Vector3(sx * hs * 0.27, hs * 0.38, hs * 0.38)
		var d := Vector3(sx * 0.15, 0.35, 1.0).normalized()
		_mesh(h, CMesh.cyl(hs * 0.15, hs * 0.17, hs * 0.16, 14), tm, CMesh.along(p, d))
		_mesh(h, CMesh.cyl(hs * 0.12, hs * 0.12, hs * 0.17, 14), fo._glow("pebble", 1.4, 0.15, 0.0, 1.0, Color("#ffb347")), CMesh.along(p + d * hs * 0.01, d))
	_mesh(h, CMesh.ring(hs * 0.58, hs * 0.66, 24), strap, Transform3D(Basis(Vector3.RIGHT, 0.35).scaled(Vector3(1.0, 1.0, 1.1)), Vector3(0, hs * 0.32, 0)))
	_mesh(h, CMesh.limb(Vector3(-hs * 0.3, hs * 0.55, -hs * 0.2), Vector3(-hs * 0.4, hs * 1.15, -hs * 0.35), hs * 0.025, hs * 0.02, Vector3.ZERO, 0.0, 5), tm)
	_mesh(h, CMesh.ball(hs * 0.06, 8, 6), fo._glow("pebble", 2.0, 0.6), Transform3D(Basis(), Vector3(-hs * 0.4, hs * 1.17, -hs * 0.35)))


## Glacia: a crystal tiara fanning up and back from the brow over a clear ice visor
func _h_tiara() -> void:
	var hs := fo.head_s
	var h := m.head
	var ice := _skin_m(_cc("glacia", "plate"), "glacia", "skin_clear")
	for k in 5:
		var f := lerpf(-0.7, 0.7, float(k) / 4.0)
		var d := Vector3(sin(f) * 0.5, 1.0, -0.45).normalized()
		_mesh(h, CMesh.crystal(hs * (0.55 + 0.35 * cos(f * 1.4)), hs * 0.06, 5), ice, CMesh.along(Vector3(sin(f) * hs * 0.4, hs * 0.42, hs * 0.15), d))
	_mesh(h, CMesh.plate(hs * 0.95, hs * 0.4, hs * 0.04, 0.6, 0.2), _skin_m(_cc("glacia", "plate2"), "glacia", "skin_clear"), Transform3D(Basis(Vector3.RIGHT, -0.25) * Basis(Vector3.UP, PI * 0.5), Vector3(0, hs * 0.22, hs * 0.5)))
	_mesh(h, CMesh.ring(hs * 0.5, hs * 0.56, 24), _metal_m(_cc("glacia", "trim"), _cc("glacia", "patina"), 0.2), Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(0, hs * 0.35, 0)))


## Mycelia: a respirator over the mouth with two filter canisters, on a strap
func _h_mask() -> void:
	var hs := fo.head_s
	var h := m.head
	var tm := _metal_m(_cc("mycelia", "trim"), _cc("mycelia", "patina"), 0.35)
	var mp := Vector3(0, -hs * 0.12, hs * 0.55)
	_mesh(h, CMesh.cyl(hs * 0.2, hs * 0.26, hs * 0.22, 14), tm, CMesh.along(mp, Vector3(0, -0.2, 1)))
	_mesh(h, CMesh.cyl(hs * 0.14, hs * 0.14, hs * 0.05, 14), fo._glow("mycelia", 1.4, 0.4), CMesh.along(mp + Vector3(0, -hs * 0.02, hs * 0.12), Vector3(0, -0.2, 1)))
	for sx: float in [-1.0, 1.0]:
		var cp := mp + Vector3(sx * hs * 0.3, -hs * 0.05, -hs * 0.05)
		var d := Vector3(sx, -0.3, 0.4).normalized()
		_mesh(h, CMesh.cyl(hs * 0.11, hs * 0.11, hs * 0.22, 12), _skin_m(_cc("mycelia", "plate"), "mycelia"), CMesh.along(cp + d * hs * 0.1, d))
		_mesh(h, CMesh.ring(hs * 0.1, hs * 0.13, 12), gem, CMesh.along(cp + d * hs * 0.2, d))
	_mesh(h, CMesh.ring(hs * 0.55, hs * 0.61, 24), strap, Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3(0, hs * 0.05, 0)))


## Aquora: a glass rebreather dome around the head on a brass collar, a valve on the side
func _h_dome() -> void:
	var hs := fo.head_s
	var h := m.head
	var glass := _skin_m(Color("#c8f4ff"), "aquora", "skin_clear")
	glass.set_shader_parameter("alpha", 0.25)
	_mesh(h, CMesh.ball(hs * 0.92, 20, 14), glass, Transform3D(Basis().scaled(Vector3(1.0, 0.95, 1.15)), Vector3(0, hs * 0.1, hs * 0.05)))
	var tm := _metal_m(_cc("aquora", "trim"), _cc("aquora", "patina"), 0.25)
	_mesh(h, CMesh.ring(hs * 0.72, hs * 0.86, 28), tm, Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, -hs * 0.35, -hs * 0.2)))
	_mesh(h, CMesh.cyl(hs * 0.1, hs * 0.1, hs * 0.18, 10), tm, CMesh.along(Vector3(hs * 0.82, -hs * 0.1, -hs * 0.1), Vector3.RIGHT))
	_mesh(h, CMesh.ball(hs * 0.08, 8, 6), fo._glow("aquora", 1.5, 0.3, 0.0, 1.0, Color("#e8fffb")), Transform3D(Basis(), Vector3(hs * 0.95, -hs * 0.1, -hs * 0.1)))


## Verdis: a crown of thorns around the head, a leaf hood over the back of the skull
func _h_crown() -> void:
	var hs := fo.head_s
	var h := m.head
	var bark := _skin_m(_cc("verdis", "plate"), "verdis")
	_mesh(h, CMesh.ring(hs * 0.52, hs * 0.62, 24), bark, Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0, hs * 0.38, -hs * 0.05)))
	for k in 7:
		var a := TAU * k / 7.0
		var p := Vector3(cos(a) * hs * 0.56, hs * 0.38 + sin(a) * hs * 0.14, sin(a) * hs * 0.56 - hs * 0.05)
		_mesh(h, CMesh.horn(p, p + Vector3(cos(a) * 0.3, 1.0, sin(a) * 0.3).normalized() * hs * (0.3 + 0.15 * (k % 2)), hs * 0.05), _metal_m(_cc("verdis", "trim"), _cc("verdis", "patina"), 0.5))
	_mesh(h, CMesh.plate(hs * 1.0, hs * 0.9, hs * 0.08, 0.7, 0.1), _skin_m(_cc("verdis", "plate2"), "verdis"), Transform3D(Basis(Vector3.RIGHT, 0.9), Vector3(0, hs * 0.3, -hs * 0.45)))


## Ferrum: a crest of iron fins along the top of the helm, a targeting monocle
func _h_crest() -> void:
	var hs := fo.head_s
	var h := m.head
	var iron := _metal_m(_cc("ferrum", "plate2"), _cc("ferrum", "patina"), 0.3)
	for k in 3:
		_mesh(h, CMesh.plate(hs * 0.08, hs * (0.9 - k * 0.2), hs * 0.5, 0.0, 0.9), iron, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, hs * (0.72 - k * 0.05), -hs * (0.1 + k * 0.25))))
	var tm := _metal_m(_cc("ferrum", "trim"), _cc("ferrum", "patina"), 0.3)
	_mesh(h, CMesh.cyl(hs * 0.13, hs * 0.13, hs * 0.25, 12), tm, CMesh.along(Vector3(hs * 0.42, hs * 0.25, hs * 0.45), Vector3(0.2, 0.0, 1.0)))
	_mesh(h, CMesh.cyl(hs * 0.1, hs * 0.1, hs * 0.26, 12), fo._glow("ferrum", 2.4, 0.4, 0.0, 1.0), CMesh.along(Vector3(hs * 0.43, hs * 0.25, hs * 0.47), Vector3(0.2, 0.0, 1.0)))


## Voltara: two tall antennae with glowing tips, a visor band across the eyes
func _h_antennae() -> void:
	var hs := fo.head_s
	var h := m.head
	var cu := _metal_m(_cc("voltara", "plate2"), _cc("voltara", "patina"), 0.25)
	for sx: float in [-1.0, 1.0]:
		var b := Vector3(sx * hs * 0.25, hs * 0.45, -hs * 0.1)
		var t := b + Vector3(sx * hs * 0.35, hs * 1.1, -hs * 0.45)
		_mesh(h, CMesh.limb(b, t, hs * 0.04, hs * 0.025, Vector3(sx * hs * 0.1, 0, hs * 0.1), 0.0, 6), cu)
		_mesh(h, CMesh.ball(hs * 0.08, 10, 6), gem, Transform3D(Basis(), t))
		_mesh(h, CMesh.cyl(hs * 0.07, hs * 0.07, hs * 0.05, 10), _metal_m(_cc("voltara", "plate"), _cc("voltara", "patina"), 0.2), CMesh.along(b + (t - b) * 0.25, t - b))
	_mesh(h, CMesh.plate(hs * 1.05, hs * 0.18, hs * 0.05, 0.5, 0.6), fo._glow("voltara", 2.0, 0.5, 0.6), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, hs * 0.22, hs * 0.48)))


## Solara: a sunburst crown - a ring of rays standing behind the head, a gem at the front
func _h_sunburst() -> void:
	var hs := fo.head_s
	var h := m.head
	var gold := _metal_m(_cc("solara", "plate2"), _cc("solara", "patina"), 0.2)
	var c := Vector3(0, hs * 0.35, -hs * 0.3)
	_mesh(h, CMesh.ring(hs * 0.42, hs * 0.5, 24), gold, Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - 0.3), c))
	for k in 9:
		var a := lerpf(-PI * 0.85, PI * 0.85, float(k) / 8.0) + PI * 0.5
		var d := Vector3(cos(a), sin(a), -0.25).normalized()
		_mesh(h, CMesh.cyl(hs * 0.012, hs * 0.045, hs * (0.55 + 0.25 * (k % 2)), 5), gold if k % 2 == 0 else _metal_m(_cc("solara", "plate"), _cc("solara", "patina"), 0.2), CMesh.along(c + d * hs * (0.75 + 0.12 * (k % 2)), d))
	_mesh(h, CMesh.crystal(hs * 0.2, hs * 0.08, 6), gem, CMesh.along(Vector3(0, hs * 0.42, hs * 0.48), Vector3(0, 1, 0.3)))


# ================================================================== modules of the other elements
## Every element of a hybrid that is not the main one adds a piece of its own to the costume
func _module(e: String) -> void:
	match e:
		"pebble":
			for k in 2:
				var a := PI * 0.5 + (k - 0.5) * 1.6
				_shell(m.body, 0.55 + k * 0.1, 0.66 + k * 0.1, a - 0.3, a + 0.3, 1.2, 0.06, _metal_m(_cc("pebble", "plate"), _cc("pebble", "patina"), 0.4), 2, 3)
				_rivets([[0.57 + k * 0.1, a - 0.2, 1.27], [0.57 + k * 0.1, a + 0.2, 1.27], [0.64 + k * 0.1, a, 1.27]], r * 0.03, trim)
		"glacia":
			var ice := _skin_m(_cc("glacia", "plate"), "glacia", "skin_clear")
			for side: float in [-1.0, 1.0]:
				for k2 in 3:
					var a2 := PI * 0.5 + side * (0.9 + k2 * 0.18)
					var o := _out(0.8, a2)
					_mesh(m.body, CMesh.crystal(r * (0.3 - k2 * 0.06), r * 0.05, 5), ice, CMesh.along(fo.L(_surf(0.8, a2, 1.18)), (o + fo.sp_up * 0.4).normalized()))
		"mycelia":
			for k3 in 3:
				var a3 := PI * 0.5 + (k3 - 1) * 0.5
				var p := _surf(0.45 + k3 * 0.05, a3, 1.2)
				_mesh(m.body, CMesh.cyl(r * 0.05, r * 0.22, r * 0.12, 12), _skin_m(_cc("mycelia", "plate2"), "mycelia"), CMesh.along(fo.L(p), _out(0.45, a3)))
				_mesh(m.body, CMesh.ring(r * 0.12, r * 0.17, 12), fo._glow("mycelia", 1.6, 0.5), CMesh.along(fo.L(p - _out(0.45, a3) * r * 0.04), _out(0.45, a3)))
		"aquora":
			var gp := _surf(0.36, PI + 0.2, 1.22)
			var tm := _metal_m(_cc("aquora", "trim"), _cc("aquora", "patina"), 0.25)
			_mesh(m.body, CMesh.cyl(r * 0.1, r * 0.1, r * 0.4, 12), tm, Transform3D(_bas(Vector3.RIGHT, fo.sp_dir), fo.L(gp)))
			_mesh(m.body, CMesh.ball(r * 0.09, 10, 6), fo._glow("aquora", 1.5, 0.3, 0.0, 1.0, Color("#e8fffb")), Transform3D(Basis(), fo.L(gp + fo.sp_dir * r * 0.24)))
		"verdis":
			_shell(m.body, 0.88, 0.94, -PI, PI, 1.08, 0.05, _skin_m(_cc("verdis", "plate2"), "verdis"), 1, 18)
			_mesh(m.body, CMesh.ball(r * 0.1, 10, 6), _skin_m(Color("#ff5fa8"), "verdis"), Transform3D(Basis().scaled(Vector3(1.2, 0.6, 1.2)), fo.L(_surf(0.91, PI * 0.5 + 0.7, 1.18))))
		"ferrum":
			_band(0.56, 0.012, 1.1, 0.04, fo._glow("ferrum", 2.6, 0.5))
			_band(0.53, 0.02, 1.08, 0.06, _metal_m(_cc("ferrum", "plate"), _cc("ferrum", "patina"), 0.3))
		"voltara":
			var sp := _surf(0.84, PI * 0.5 - 0.6, 1.15)
			var up := (_out(0.84, PI * 0.5 - 0.6) + fo.sp_up).normalized()
			for k4 in 3:
				_mesh(m.body, CMesh.cyl(r * (0.1 - k4 * 0.015), r * (0.1 - k4 * 0.015), r * 0.04, 12), _metal_m(_cc("voltara", "plate"), _cc("voltara", "patina"), 0.2), CMesh.along(fo.L(sp + up * k4 * r * 0.07), up))
			_mesh(m.body, CMesh.ball(r * 0.06, 8, 6), fo._glow("voltara", 2.6, 0.6, 0.6), Transform3D(Basis(), fo.L(sp + up * r * 0.24)))
		_:
			var lp := _surf(0.72, -PI * 0.5 + 0.4, 1.2)
			var o5 := _out(0.72, -PI * 0.5 + 0.4)
			_mesh(m.body, CMesh.ring(r * 0.08, r * 0.12, 14), _metal_m(_cc("solara", "plate2"), _cc("solara", "patina"), 0.2), Transform3D(_bas(Vector3.RIGHT, o5), fo.L(lp)))
			_mesh(m.body, CMesh.crystal(r * 0.16, r * 0.07, 6), fo._glow("solara", 2.6, 0.4, 0.0, 1.0), Transform3D(_bas(Vector3.RIGHT, o5), fo.L(lp - o5 * r * 0.03)))


## Melee fighters with arms: plated cuffs with a glowing band on both forearms
func _gauntlets() -> void:
	for a: Dictionary in m.arms:
		var el: Node3D = a["elbow"]
		var rr := r * 0.16
		_mesh(el, CMesh.cyl(rr * 1.25, rr * 1.05, rr * 2.2, 10), trim, Transform3D(Basis(), Vector3(0, -r * 0.55, 0)))
		_mesh(el, CMesh.ring(rr * 1.05, rr * 1.35, 16), gem, Transform3D(Basis(), Vector3(0, -r * 0.42, 0)))
	m.weapon = {"melee": true, "el": wel, "arms": true}


# ================================================================== weapon mounts
## The shoulder socket and the two joints that aim: yaw (around the body's up) and pitch
func _mount() -> Array:
	var tt := 0.8
	var base := _surf(tt, PI * 0.5 - 0.95, 1.02)
	var out := (base - fo.sp(tt)).normalized()
	_mesh(m.body, CMesh.ball(r * 0.17, 10, 6), trim, Transform3D(Basis(), fo.L(base)))
	_mesh(m.body, CMesh.plate(r * 0.7, r * 0.6, r * 0.1, 0.5, 0.6), plate, Transform3D(_bas(fo.sp_dir.cross(out), out) * Basis(Vector3.UP, PI * 0.5), fo.L(base - out * r * 0.02)))
	var yaw := fo._node(m.body, fo.L(base + out * r * 0.12 + fo.sp_up * r * 0.08))
	# the yaw joint's own frame: y = world up of the model, z = model forward
	yaw.basis = Basis()
	_mesh(yaw, CMesh.cyl(r * 0.09, r * 0.11, r * 0.16, 10), trim)
	var pitch := fo._node(yaw, Vector3(0, r * 0.12, 0))
	_mesh(pitch, CMesh.ball(r * 0.1, 10, 6), trim)
	return [yaw, pitch]


func _mount_ranged() -> void:
	var j := _mount()
	var yaw: Node3D = j[0]
	var pitch: Node3D = j[1]
	var recoil := fo._node(pitch, Vector3.ZERO)
	var lw := r * 2.1                       # weapon length
	var muzzle := _gun(recoil, wel, lw)
	m.weapon = {"yaw": yaw, "pitch": pitch, "recoil": recoil, "muzzle": muzzle, "melee": false, "el": wel,
		"rest_yaw": yaw.basis, "rest_pitch": pitch.basis, "len": lw}


func _mount_melee() -> void:
	var j := _mount()
	var yaw: Node3D = j[0]
	var pitch: Node3D = j[1]
	# a short upper arm out to the side, then the weapon held forward
	var upper := fo._node(pitch, Vector3.ZERO)
	_mesh(upper, CMesh.limb(Vector3.ZERO, Vector3(r * 0.25, 0, r * 0.35), r * 0.07, r * 0.06, Vector3.ZERO, 0.1, 8), trim)
	var swing := fo._node(upper, Vector3(r * 0.25, 0, r * 0.35))
	_mesh(swing, CMesh.ball(r * 0.08, 8, 6), trim)
	var lw := r * 2.4
	var tip := _blade(swing, wel, lw)
	m.weapon = {"yaw": yaw, "pitch": pitch, "swing": swing, "muzzle": tip, "melee": true, "el": wel,
		"rest_yaw": yaw.basis, "rest_pitch": pitch.basis, "rest_swing": swing.basis, "len": lw}


# ================================================================== the guns (barrel along +z)
func _gun(p: Node3D, e: String, lw: float) -> Node3D:
	var met := fo._metal(e)
	var met2 := fo._metal(e, "metal2")
	var glow := fo._glow(gel, 2.8, 0.4, 0.5 if gel == "voltara" else 0.0)
	var br := lw * 0.09
	var muzzle_z := lw * 0.85
	match e:
		"pebble":
			# Quarry mortar: short wide barrel with bands, a hopper of stones on top
			_mesh(p, CMesh.cyl(br * 1.5, br * 1.25, lw * 0.6, 12), met, CMesh.along(Vector3(0, 0, lw * 0.35), Vector3.BACK))
			for i in 3:
				_mesh(p, CMesh.ring(br * 1.3, br * 1.7, 16), met2, CMesh.along(Vector3(0, 0, lw * (0.15 + i * 0.22)), Vector3.BACK))
			_mesh(p, CMesh.box(Vector3(br * 1.8, br * 1.4, br * 2.2)), met2, Transform3D(Basis(), Vector3(0, br * 2.0, lw * 0.12)))
			for k in 4:
				_mesh(p, CMesh.ball(br * 0.45, 6, 4), fo._skin_of("pebble"), Transform3D(Basis(), Vector3((k % 2 - 0.5) * br * 0.9, br * 2.8, lw * 0.12 + (k / 2 - 0.5) * br)))
			_mesh(p, CMesh.ring(br * 1.0, br * 1.35, 16), glow, CMesh.along(Vector3(0, 0, lw * 0.66), Vector3.BACK))
			muzzle_z = lw * 0.68
		"glacia":
			# Frost lance: a long crystal prism in a frame of cooling fins, glowing core
			_mesh(p, CMesh.crystal(lw * 0.95, br * 0.9, 6), fo._skin_of("glacia", "skin_clear"), CMesh.along(Vector3(0, 0, lw * 0.0), Vector3.BACK))
			_mesh(p, CMesh.cyl(br * 0.35, br * 0.25, lw * 0.7, 6), glow, CMesh.along(Vector3(0, 0, lw * 0.4), Vector3.BACK))
			for k2 in 3:
				var a := TAU * k2 / 3.0
				_mesh(p, CMesh.plate(br * 1.6, lw * 0.45, br * 0.25, 0.0, 0.9), met2, Transform3D(Basis(Vector3.BACK, a), Vector3(0, 0, lw * 0.3)) * Transform3D(Basis(), Vector3(0, br * 1.1, 0)))
			muzzle_z = lw * 0.95
		"mycelia":
			# Spore mortar: a living bulb with a fungal cap and glowing pores, fed by a tube
			_mesh(p, CMesh.ball(br * 2.0, 12, 8), fo._skin_of("mycelia"), Transform3D(Basis().scaled(Vector3(1, 0.9, 1.3)), Vector3(0, 0, lw * 0.18)))
			_mesh(p, CMesh.limb(Vector3(0, 0, lw * 0.35), Vector3(0, br * 0.3, lw * 0.75), br * 0.9, br * 0.7, Vector3(0, br * 0.5, 0), 0.2, 10), fo._skin_of("mycelia"))
			_mesh(p, CMesh.cyl(br * 1.6, br * 0.6, br * 0.6, 14), fo._role("horn"), CMesh.along(Vector3(0, br * 1.7, lw * 0.15), Vector3.UP))
			for k3 in 5:
				var q := Vector3(cos(k3 * 1.3) * br * 1.7, sin(k3 * 1.3) * br * 1.5, lw * 0.18 + (k3 - 2) * br * 0.3)
				_mesh(p, CMesh.ball(br * 0.25, 6, 4), glow, Transform3D(Basis(), q))
			_mesh(p, CMesh.ring(br * 0.6, br * 0.95, 14), glow, CMesh.along(Vector3(0, br * 0.3, lw * 0.76), Vector3.BACK))
			muzzle_z = lw * 0.78
		"aquora":
			# Hydro harpoon: a brass pressure tank under the barrel, a barbed tip, a pearl gauge
			_mesh(p, CMesh.cyl(br * 0.6, br * 0.6, lw * 0.8, 10), met, CMesh.along(Vector3(0, br * 0.5, lw * 0.4), Vector3.BACK))
			_mesh(p, CMesh.cyl(br * 1.2, br * 1.2, lw * 0.4, 12), met2, CMesh.along(Vector3(0, -br * 0.9, lw * 0.25), Vector3.BACK))
			for sz: float in [0.05, 0.45]:
				_mesh(p, CMesh.ball(br * 1.2, 10, 6), met2, Transform3D(Basis(), Vector3(0, -br * 0.9, lw * sz)))
			_mesh(p, CMesh.horn(Vector3(0, br * 0.5, lw * 0.8), Vector3(0, br * 0.5, lw * 1.05), br * 0.55), fo._role("horn"))
			for sx: float in [-1.0, 1.0]:
				_mesh(p, CMesh.horn(Vector3(0, br * 0.5, lw * 0.9), Vector3(sx * br * 0.9, br * 0.5, lw * 0.82), br * 0.2), fo._role("horn"))
			_mesh(p, CMesh.ball(br * 0.5, 10, 6), fo._glow("aquora", 1.6, 0.3, 0.0, 1.0, Color("#e8fffb")), Transform3D(Basis(), Vector3(br * 1.0, -br * 0.9, lw * 0.25)))
			muzzle_z = lw * 1.05
		"verdis":
			# Thorn crossbow: a wooden stock, two curved limbs, a taut string and a thorn bolt
			var wood := fo._role("limb")
			_mesh(p, CMesh.cyl(br * 0.6, br * 0.5, lw * 0.9, 8), wood, CMesh.along(Vector3(0, 0, lw * 0.4), Vector3.BACK))
			var lim: Array = []
			for sx2: float in [-1.0, 1.0]:
				var tipp := Vector3(sx2 * lw * 0.45, 0, lw * 0.6)
				_mesh(p, CMesh.horn(Vector3(0, 0, lw * 0.78), tipp, br * 0.45, Vector3(0, 0, lw * 0.12)), wood)
				lim.append(tipp)
			var mid := Vector3(0, 0, lw * 0.5)
			for tp: Vector3 in lim:
				_mesh(p, CMesh.limb(tp, mid, br * 0.08, br * 0.08, Vector3.ZERO, 0.0, 4), fo._role("horn"))
			_mesh(p, CMesh.horn(Vector3(0, br * 0.4, lw * 0.5), Vector3(0, br * 0.4, lw * 1.0), br * 0.25), fo._skin_of("verdis"))
			_mesh(p, CMesh.ball(br * 0.35, 8, 6), glow, Transform3D(Basis(), Vector3(0, br * 0.7, lw * 0.3)))
			muzzle_z = lw * 1.0
		"ferrum":
			# Rivet cannon: thick barrel with cooling ribs, a furnace breech with a glowing slit
			_mesh(p, CMesh.cyl(br * 1.15, br * 1.3, lw * 0.75, 12), met, CMesh.along(Vector3(0, 0, lw * 0.45), Vector3.BACK))
			for i2 in 4:
				_mesh(p, CMesh.ring(br * 1.25, br * 1.6, 16), met, CMesh.along(Vector3(0, 0, lw * (0.25 + i2 * 0.13)), Vector3.BACK))
			_mesh(p, CMesh.box(Vector3(br * 2.8, br * 2.4, br * 2.6)), met2, Transform3D(Basis(), Vector3(0, 0, lw * 0.02)))
			_mesh(p, CMesh.box(Vector3(br * 2.0, br * 0.35, br * 0.2)), glow, Transform3D(Basis(), Vector3(0, br * 0.4, lw * 0.02 + br * 1.35)))
			_mesh(p, CMesh.ring(br * 0.8, br * 1.15, 16), glow, CMesh.along(Vector3(0, 0, lw * 0.83), Vector3.BACK))
			muzzle_z = lw * 0.85
		"voltara":
			# Coil rifle: a slim barrel threaded through spinning copper coils, a capacitor orb
			_mesh(p, CMesh.cyl(br * 0.45, br * 0.45, lw, 8), met2, CMesh.along(Vector3(0, 0, lw * 0.5), Vector3.BACK))
			var coils := fo._node(p, Vector3(0, 0, lw * 0.5))
			for i3 in 4:
				_mesh(coils, CMesh.ring(br * 0.8, br * 1.2, 16), met, CMesh.along(Vector3(0, 0, (i3 - 1.5) * lw * 0.16), Vector3.BACK))
			m.spinners.append([coils, Vector3.BACK, 6.0])
			_mesh(p, CMesh.ball(br * 1.2, 12, 8), glow, Transform3D(Basis(), Vector3(0, 0, lw * 0.02)))
			_mesh(p, CMesh.ring(br * 1.2, br * 1.5, 16), met, CMesh.along(Vector3(0, 0, lw * 0.02), Vector3.UP))
			muzzle_z = lw * 1.0
			m.arc_points.append(coils)
		_:
			# Prism emitter (Solara, the Sun): a golden dish with a crystal held at its focus
			_mesh(p, CMesh.cyl(br * 2.4, br * 0.8, br * 0.9, 16), met, CMesh.along(Vector3(0, 0, lw * 0.3), Vector3.BACK))
			for k4 in 3:
				var a4 := TAU * k4 / 3.0
				var s0 := Vector3(cos(a4) * br * 2.0, sin(a4) * br * 2.0, lw * 0.33)
				_mesh(p, CMesh.limb(s0, Vector3(0, 0, lw * 0.75), br * 0.12, br * 0.1, Vector3.ZERO, 0.0, 4), met2)
			_mesh(p, CMesh.crystal(br * 2.2, br * 0.55, 6), glow, CMesh.along(Vector3(0, 0, lw * 0.62), Vector3.BACK))
			_mesh(p, CMesh.ring(br * 2.3, br * 2.6, 24), met2, CMesh.along(Vector3(0, 0, lw * 0.34), Vector3.BACK))
			muzzle_z = lw * 0.85
	# a grip / mount block under the weapon, joining it to the pitch joint
	_mesh(p, CMesh.box(Vector3(lw * 0.08, lw * 0.1, lw * 0.22)), met2, Transform3D(Basis(), Vector3(0, -lw * 0.07, lw * 0.1)))
	var mz := fo._node(p, Vector3(0, 0, muzzle_z))
	return mz


# ================================================================== the melee weapons (along +z)
func _blade(p: Node3D, e: String, lw: float) -> Node3D:
	var met := fo._metal(e)
	var met2 := fo._metal(e, "metal2")
	var glow := fo._glow(gel, 2.6, 0.45, 0.5 if gel == "voltara" else 0.0)
	var sr := lw * 0.035                   # shaft radius
	var shaft_mat: Material = met2
	if e in ["verdis", "mycelia"]:
		shaft_mat = fo._role("limb")
	_mesh(p, CMesh.limb(Vector3(0, 0, -lw * 0.1), Vector3(0, 0, lw * 0.62), sr, sr * 0.9, Vector3.ZERO, 0.05, 8), shaft_mat)
	var tip := lw
	match e:
		"pebble":
			_mesh(p, CMesh.tube([Vector3(0, 0, lw * 0.6), Vector3(0, 0, lw * 0.78), Vector3(0, 0, lw * 0.95)], [Vector2(sr * 3.0, sr * 3.0), Vector2(sr * 4.2, sr * 3.8), Vector2(sr * 2.6, sr * 2.6)], 10, 0.3, 0.5, 7.0), fo._skin_of("pebble"))
			for z in [0.66, 0.88]:
				_mesh(p, CMesh.ring(sr * 3.2, sr * 4.0, 14), met, CMesh.along(Vector3(0, 0, lw * z), Vector3.BACK))
			tip = lw * 0.95
		"glacia":
			_mesh(p, CMesh.crystal(lw * 0.55, sr * 2.2, 4), fo._skin_of("glacia", "skin_clear"), CMesh.along(Vector3(0, 0, lw * 0.55), Vector3.BACK, Vector3(0.45, 1, 1.4)))
			_mesh(p, CMesh.cyl(sr * 0.7, sr * 0.2, lw * 0.45, 4), glow, CMesh.along(Vector3(0, 0, lw * 0.78), Vector3.BACK))
			tip = lw * 1.1
		"mycelia":
			_mesh(p, CMesh.cyl(sr * 1.0, sr * 5.0, sr * 3.0, 16), fo._role("horn"), CMesh.along(Vector3(0, 0, lw * 0.82), Vector3.BACK))
			_mesh(p, CMesh.cyl(sr * 4.6, sr * 4.6, sr * 0.6, 16), glow, CMesh.along(Vector3(0, 0, lw * 0.77), Vector3.BACK))
			tip = lw * 0.88
		"aquora":
			for sx: float in [-1.0, 0.0, 1.0]:
				_mesh(p, CMesh.horn(Vector3(sx * sr * 2.0, 0, lw * 0.66), Vector3(sx * sr * 2.6, 0, lw * (1.0 if sx == 0.0 else 0.9)), sr * 0.8), met)
			_mesh(p, CMesh.limb(Vector3(-sr * 2.2, 0, lw * 0.64), Vector3(sr * 2.2, 0, lw * 0.64), sr * 0.8, sr * 0.8, Vector3.ZERO, 0.0, 6), met)
			_mesh(p, CMesh.ball(sr * 1.3, 10, 6), fo._glow("aquora", 1.6, 0.3, 0.0, 1.0, Color("#e8fffb")), Transform3D(Basis(), Vector3(0, 0, lw * 0.6)))
			tip = lw
		"verdis":
			_mesh(p, CMesh.plate(sr * 3.5, lw * 0.35, sr * 0.6, 0.15, 0.2), fo._skin_of("verdis"), Transform3D(Basis(), Vector3(0, 0, lw * 0.8)))
			for k in 4:
				var q := Vector3(0, sr, lw * (0.2 + k * 0.1))
				_mesh(p, CMesh.horn(q, q + Vector3((k % 2 - 0.5) * sr * 4.0, sr * 1.5, sr), sr * 0.4), fo._role("horn"))
			tip = lw * 0.98
		"ferrum":
			_mesh(p, CMesh.box(Vector3(sr * 6.0, sr * 4.0, sr * 4.0)), met, Transform3D(Basis(), Vector3(0, 0, lw * 0.75)))
			_mesh(p, CMesh.box(Vector3(sr * 4.4, sr * 0.5, sr * 3.0)), glow, Transform3D(Basis(), Vector3(0, -sr * 2.05, lw * 0.75)))
			for sy: float in [-1.0, 1.0]:
				_mesh(p, CMesh.box(Vector3(sr * 6.4, sr * 4.4, sr * 0.6)), met2, Transform3D(Basis(), Vector3(0, 0, lw * 0.75 + sy * sr * 1.8)))
			tip = lw * 0.8
		"voltara":
			_mesh(p, CMesh.horn(Vector3(0, 0, lw * 0.62), Vector3(0, 0, lw * 1.0), sr * 1.6), met)
			for k2 in 3:
				_mesh(p, CMesh.ring(sr * 1.4, sr * 2.2, 14), met2, CMesh.along(Vector3(0, 0, lw * (0.5 + k2 * 0.05)), Vector3.BACK))
			_mesh(p, CMesh.ball(sr * 1.4, 8, 6), glow, Transform3D(Basis(), Vector3(0, 0, lw * 0.7)))
			tip = lw
		_:
			_mesh(p, CMesh.box(Vector3(sr * 5.0, sr * 1.4, sr * 1.4)), met, Transform3D(Basis(), Vector3(0, 0, lw * 0.6)))
			_mesh(p, CMesh.crystal(lw * 0.45, sr * 2.0, 4), glow, CMesh.along(Vector3(0, 0, lw * 0.62), Vector3.BACK, Vector3(1.0, 1, 0.3)))
			tip = lw * 1.05
	return fo._node(p, Vector3(0, 0, tip))
