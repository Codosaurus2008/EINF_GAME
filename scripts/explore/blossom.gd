class_name Blossom
extends RefCounted
## Flowers built petal by petal (one light mesh each, 60 - 170 triangles). Vertex colour: rgb,
## alpha 1 = petal (takes the plant's own petal colour), 0 = stem, leaf, heart of the flower.
## UV.y = 0 at the ground .. 1 at the top (how far the wind moves it).

const STEM := Color(0.10, 0.20, 0.045, 0.0)
const LEAF := Color(0.085, 0.19, 0.04, 0.0)

var v := PackedVector3Array()
var nn := PackedVector3Array()
var uv := PackedVector2Array()
var col := PackedColorArray()
var idx := PackedInt32Array()
var top := 0.4
var far := false                # the light version for flowers further away (20 - 40 triangles)


static func make(rng: RandomNumberGenerator, kind: String, heart: Color, light := false) -> ArrayMesh:
	var b := Blossom.new()
	b.far = light
	var hc := heart.srgb_to_linear()
	hc.a = 0.0
	match kind:
		"daisy":
			b.top = 0.40
			var tip := b._stem(rng, 0.40, 0.05)
			b._leaves(rng, 3, 0.13, 0.022)
			b._petals(rng, tip, 13, 0.062, 0.017, 0.12, 0.25, 0.012)
			b._dome(tip + Vector3(0, 0.004, 0), 0.021, 0.014, hc)
		"poppy":
			b.top = 0.44
			var tip := b._stem(rng, 0.44, 0.08)
			b._leaves(rng, 4, 0.12, 0.028)
			b._petals(rng, tip, 5, 0.062, 0.062, 0.95, -0.35, 0.004)
			b._dome(tip + Vector3(0, 0.008, 0), 0.013, 0.018, hc)
		"star":
			b.top = 0.28
			for k in 3:
				var tip := b._stem(rng, rng.randf_range(0.18, 0.30), 0.10, Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05)))
				b._petals(rng, tip, 5, 0.036, 0.021, 0.35, 0.2, 0.003)
				b._dome(tip + Vector3(0, 0.002, 0), 0.008, 0.007, hc)
			b._leaves(rng, 4, 0.10, 0.018)
		"lily":
			b.top = 0.50
			var tip := b._stem(rng, 0.48, 0.05)
			b._leaves(rng, 5, 0.24, 0.026)
			b._petals(rng, tip, 6, 0.105, 0.032, 1.05, 0.85, 0.004)
			for q in 5:
				var a := q * TAU / 5.0
				b._rod(tip, tip + Vector3(cos(a) * 0.022, 0.075, sin(a) * 0.022), 0.0016, hc)
		"orchid":
			b.top = 0.46
			b._stem(rng, 0.46, 0.22)
			b._leaves(rng, 4, 0.20, 0.036)
			for q in 5:
				var k := 0.5 + 0.12 * q
				var a := q * 2.4
				b._petals(rng, b._on_stem(k) + Vector3(cos(a), 0.1, sin(a)) * 0.018, 5, 0.034, 0.024, 0.25, 0.3, 0.002, Vector3(cos(a), 0.55, sin(a)))
		"bell":
			b.top = 0.42
			b._stem(rng, 0.42, 0.26)
			b._leaves(rng, 5, 0.18, 0.014)
			for q in 6:
				var k := 0.48 + 0.10 * q
				var a := q * 2.1 + rng.randf() * 0.5
				var at := b._on_stem(k) + Vector3(cos(a), 0.0, sin(a)) * 0.03
				b._rod(b._on_stem(k), at, 0.0016, STEM)
				b._bell(at, 0.021, 0.034)
		"spike":
			b.top = 0.56
			b._stem(rng, 0.56, 0.05)
			b._leaves(rng, 6, 0.20, 0.020)
			var cnt := 9 if light else 26
			for q in cnt:
				var k := 0.42 + 0.57 * q / float(cnt)
				var a := q * 2.4
				var w := (0.022 * (1.0 - (k - 0.42) * 1.15) + 0.006) * (1.8 if light else 1.0)
				var out := Vector3(cos(a), 0.45, sin(a)).normalized()
				b._floret(b._on_stem(k), out, w * 1.5, w)
		"globe":
			b.top = 0.46
			var tip := b._stem(rng, 0.44, 0.05)
			b._leaves(rng, 4, 0.22, 0.018)
			var cnt := 13 if light else 40
			for q in cnt:
				var y := 1.0 - 2.0 * (q + 0.5) / float(cnt)
				var a := q * 2.39996
				var o := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
				b._floret(tip + o * 0.020, o, 0.024, 0.022 if light else 0.011)
		"puff":
			b.top = 0.36
			var tip := b._stem(rng, 0.36, 0.07)
			b._leaves(rng, 3, 0.11, 0.02)
			b._ball(tip, 0.030, true)
			var cnt := 8 if light else 22
			for q in cnt:
				var y := 1.0 - 2.0 * (q + 0.5) / float(cnt)
				var a := q * 2.39996
				var o := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
				b._floret(tip + o * (0.008 if light else 0.026), o, 0.04 if light else 0.022, 0.018 if light else 0.006)
		"crystal":
			b.top = 0.30
			for q in 6:
				var a := q * TAU / 6.0 + rng.randf() * 0.5
				var lean := Vector3(cos(a) * 0.45, 1.0, sin(a) * 0.45).normalized()
				b._shard(Vector3(cos(a), 0, sin(a)) * 0.02, lean, rng.randf_range(0.10, 0.22), 0.012)
			b._shard(Vector3.ZERO, Vector3.UP, 0.29, 0.016)
	return b._commit()


var _sx := 0.0
var _sz := 0.0
var _sh := 0.4
var _so := Vector2.ZERO


func _on_stem(k: float) -> Vector3:
	return Vector3(_so.x + _sx * k * k, _sh * (k - 0.06 * k * k * absf(_sx) * 6.0), _so.y + _sz * k * k)


func _add(p: Vector3, n: Vector3, c: Color) -> int:
	v.append(p)
	nn.append(n)
	uv.append(Vector2(0.5, clampf(p.y / top, 0.0, 1.0)))
	col.append(c)
	return v.size() - 1


## A thin three-sided stem that bends to one side. Returns its tip.
func _stem(rng: RandomNumberGenerator, h: float, bend: float, at := Vector2.ZERO) -> Vector3:
	var a := rng.randf() * TAU
	_sx = cos(a) * bend
	_sz = sin(a) * bend
	_sh = h
	_so = at
	if far:
		var i := _add(_on_stem(0.0) - Vector3(0.004, 0, 0), Vector3.BACK, STEM * 0.8)
		_add(_on_stem(0.0) + Vector3(0.004, 0, 0), Vector3.BACK, STEM * 0.8)
		_add(_on_stem(1.0), Vector3.BACK, STEM * 1.1)
		_add(_on_stem(0.55) + Vector3(0, 0, 0.004), Vector3.BACK, STEM)
		idx.append_array(PackedInt32Array([i, i + 1, i + 2]))
		return _on_stem(1.0)
	var prev := -1
	for s in 4:
		var k := s / 3.0
		var c := _on_stem(k)
		var r := lerpf(0.0042, 0.0024, k)
		var first := v.size()
		for q in 3:
			var o := Vector3(cos(q * TAU / 3.0), 0, sin(q * TAU / 3.0))
			_add(c + o * r, o, STEM * (0.7 + 0.5 * k))
		if prev >= 0:
			for q in 3:
				var q2 := (q + 1) % 3
				idx.append_array(PackedInt32Array([prev + q, prev + q2, first + q, prev + q2, first + q2, first + q]))
		prev = first
	return _on_stem(1.0)


func _rod(a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var i := _add(a - s, Vector3.UP, c)
	_add(a + s, Vector3.UP, c)
	_add(b + s, Vector3.UP, c)
	_add(b - s, Vector3.UP, c)
	idx.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))


## Narrow leaves from the foot, bending outwards
func _leaves(rng: RandomNumberGenerator, count: int, l: float, w: float) -> void:
	if far:
		return
	for q in count:
		var a := q * TAU / count + rng.randf() * 0.8
		var o := Vector3(cos(a), 0, sin(a))
		var s := o.cross(Vector3.UP)
		var ll := l * rng.randf_range(0.7, 1.15)
		var rise := rng.randf_range(0.6, 1.3)
		var p0 := Vector3(_so.x, 0.0, _so.y)
		var prev := -1
		for k in 4:
			var t := k / 3.0
			var c := p0 + (o * t + Vector3.UP * (t * rise - t * t * rise * 0.75)) * ll
			var ww := w * sin(PI * clampf(t * 0.86 + 0.10, 0.0, 1.0)) * 0.5
			var n := (Vector3.UP * 0.8 + o * (t - 0.4)).normalized()
			var i := _add(c - s * ww + Vector3.UP * ww * 0.5, n, LEAF * (0.75 + 0.5 * t))
			_add(c, n, LEAF * (0.65 + 0.4 * t))
			_add(c + s * ww + Vector3.UP * ww * 0.5, n, LEAF * (0.75 + 0.5 * t))
			if prev >= 0:
				idx.append_array(PackedInt32Array([prev, prev + 1, i, prev + 1, i + 1, i, prev + 1, prev + 2, i + 1, prev + 2, i + 2, i + 1]))
			prev = i


## A ring of petals. open: how steep they rise (0 flat .. 1 upright), curl: the tips bend back
func _petals(rng: RandomNumberGenerator, at: Vector3, count: int, l: float, w: float, rise: float, curl: float, r0: float, axis := Vector3.UP) -> void:
	var ax := axis.normalized()
	var e := ax.cross(Vector3.FORWARD if absf(ax.z) < 0.9 else Vector3.RIGHT).normalized()
	var f := ax.cross(e)
	if far:
		# each petal is one leaf-shaped piece (two triangles)
		var cc := mini(count, 7)
		var wide := w * count / float(cc)
		for q in cc:
			var a := q * TAU / cc
			var o := e * cos(a) + f * sin(a)
			var s := o.cross(ax) * wide * 0.5
			var d := o * cos(rise) + ax * sin(rise)
			var b := at + o * r0
			var n := (ax * cos(rise) - o * sin(rise) * 0.5).normalized()
			var i := _add(b, n, Color(0.6, 0.6, 0.6, 1.0))
			_add(b + d * l * 0.62 - s, n, Color(0.98, 0.98, 0.98, 1.0))
			_add(b + (d + (ax * -curl * 0.3)) * l, n, Color(1.05, 1.05, 1.05, 1.0))
			_add(b + d * l * 0.62 + s, n, Color(0.98, 0.98, 0.98, 1.0))
			idx.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
		return
	for q in count:
		var a := q * TAU / count + rng.randf_range(-0.06, 0.06)
		var o := e * cos(a) + f * sin(a)
		var s := o.cross(ax)
		var ll := l * rng.randf_range(0.9, 1.08)
		var tilt := rise + rng.randf_range(-0.08, 0.08) + (0.12 if q % 2 == 0 else 0.0)
		var prev := -1
		var c := at + o * r0
		var ang := tilt
		for k in 4:
			var t := k / 3.0
			if k > 0:
				c += (o * cos(ang) + ax * sin(ang)) * ll / 3.0
				ang -= curl * 0.8
			var ww := w * 0.5 * (0.42 + 0.58 * sin(PI * clampf(t * 0.78 + 0.18, 0.0, 1.0))) * (0.35 if k == 3 else 1.0)
			var n := (ax * cos(ang) - o * sin(ang)).normalized()
			# darker at the base, a paler edge
			var sh := lerpf(0.55, 1.1, smoothstep(0.0, 0.6, t))
			var cc := Color(sh, sh, sh, 1.0)
			var i := _add(c - s * ww + n * ww * 0.28, (n - s * 0.35).normalized(), cc)
			_add(c, n, Color(sh * 0.86, sh * 0.84, sh * 0.84, 1.0))
			_add(c + s * ww + n * ww * 0.28, (n + s * 0.35).normalized(), cc)
			if prev >= 0:
				idx.append_array(PackedInt32Array([prev, prev + 1, i, prev + 1, i + 1, i, prev + 1, prev + 2, i + 1, prev + 2, i + 2, i + 1]))
			prev = i


## One small two-triangle petal of a flower head made of many
func _floret(at: Vector3, out: Vector3, l: float, w: float) -> void:
	var s := out.cross(Vector3.UP if absf(out.y) < 0.95 else Vector3.RIGHT).normalized()
	var i := _add(at, out, Color(0.5, 0.5, 0.5, 1.0))
	_add(at + out * l * 0.6 - s * w, (out - s * 0.4).normalized(), Color(0.95, 0.95, 0.95, 1.0))
	_add(at + out * l, out, Color(1.15, 1.15, 1.15, 1.0))
	_add(at + out * l * 0.6 + s * w, (out + s * 0.4).normalized(), Color(0.95, 0.95, 0.95, 1.0))
	idx.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))


func _dome(at: Vector3, r: float, h: float, c: Color) -> void:
	if far:
		var i := _add(at + Vector3(-r, h * 0.5, 0), Vector3.UP, c)
		_add(at + Vector3(0, h * 0.7, -r), Vector3.UP, c)
		_add(at + Vector3(r, h * 0.5, 0), Vector3.UP, c)
		_add(at + Vector3(0, h * 0.7, r), Vector3.UP, c)
		idx.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
		return
	var tip := _add(at + Vector3(0, h, 0), Vector3.UP, c * 1.2)
	var first := v.size()
	for q in 7:
		var o := Vector3(cos(q * TAU / 7.0), 0, sin(q * TAU / 7.0))
		_add(at + o * r, (o + Vector3.UP * 0.7).normalized(), c * 0.75)
	for q in 7:
		idx.append_array(PackedInt32Array([tip, first + (q + 1) % 7, first + q]))


func _ball(at: Vector3, r: float, petal: bool) -> void:
	if far:
		return
	var rows := 4
	var seg := 7
	var first := v.size()
	for y in rows + 1:
		var a := PI * y / rows
		for q in seg:
			var o := Vector3(sin(a) * cos(q * TAU / seg), cos(a), sin(a) * sin(q * TAU / seg))
			var sh := 0.7 + 0.4 * o.y
			_add(at + o * r, o, Color(sh, sh, sh, 1.0 if petal else 0.0))
	for y in rows:
		for q in seg:
			var i := first + y * seg + q
			var i2 := first + y * seg + (q + 1) % seg
			idx.append_array(PackedInt32Array([i, i2, i + seg, i2, i2 + seg, i + seg]))


## A hanging bell with a flared, notched rim
func _bell(at: Vector3, r: float, h: float) -> void:
	var seg := 3 if far else 6
	var prof: Array = [[0.3, 0.0], [1.35, 1.0]] if far else [[0.15, 0.0], [0.75, 0.22], [0.8, 0.65], [1.25, 1.0]]
	var rows := prof.size()
	var first := v.size()
	for y in rows:
		var e: Array = prof[y]
		for q in seg:
			var o := Vector3(cos(q * TAU / seg), 0, sin(q * TAU / seg))
			var sh := lerpf(0.6, 1.15, y / float(rows - 1))
			_add(at + o * r * float(e[0]) - Vector3(0, h * float(e[1]), 0), (o + Vector3.UP * 0.3).normalized(), Color(sh, sh, sh, 1.0))
	for y in rows - 1:
		for q in seg:
			var i := first + y * seg + q
			var i2 := first + y * seg + (q + 1) % seg
			idx.append_array(PackedInt32Array([i, i2, i + seg, i2, i2 + seg, i + seg]))


func _shard(at: Vector3, d: Vector3, l: float, r: float) -> void:
	var s := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP).normalized()
	var f := d.cross(s)
	var tip := _add(at + d * l, d, Color(1.3, 1.3, 1.3, 1.0))
	var first := v.size()
	for q in 5:
		var o := s * cos(q * TAU / 5.0) + f * sin(q * TAU / 5.0)
		_add(at + o * r * 0.8, o, Color(0.45, 0.45, 0.45, 1.0))
		_add(at + o * r + d * l * 0.7, o, Color(0.95, 0.95, 0.95, 1.0))
	for q in 5:
		var i := first + q * 2
		var i2 := first + ((q + 1) % 5) * 2
		idx.append_array(PackedInt32Array([i, i2, i + 1, i2, i2 + 1, i + 1, i + 1, i2 + 1, tip]))


func _commit() -> ArrayMesh:
	return Meadow._mesh(v, nn, uv, PackedVector2Array(), col, idx)
