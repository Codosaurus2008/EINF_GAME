class_name ArenaMap
extends RefCounted
## The place of a battle, seen from above: a field of square tiles, higher than wide. You come from below,
## the others from above. The upper half is the lower half turned around, so nobody has the better side.
##   #  rock: stops everybody and every shot        x  cover: the same, but it breaks after a few hits
##   b  bushes: whoever stands in them is not seen  ~  water, lava, a charged pool: nobody walks there,
##                                                     shots fly over it

const W := 15
const H := 19
const TILE := 1.5
const FREE := 0
const WALL := 1
const COVER := 2
const BUSH := 3
const POOL := 4
const COVER_HP := 4.0                # full volleys a piece of cover stands
const ZONE := 3                      # so many rows at each end are always free: there the teams begin

## The lower halves: first the row across the middle, last your own edge
const PLANS := [
	# the crossing
	["#..~~..x..~~..#",
	"#.............#",
	"....#.....#....",
	".xx.#.bbb.#.xx.",
	"......bbb......",
	"..b.........b..",
	"..bb..#x#..bb.."],
	# two lanes
	["...#..~~~..#...",
	".x.#..~~~..#.x.",
	".x...........x.",
	".....#.b.#.....",
	"bb...#.b.#...bb",
	"bb...........bb",
	"....xx...xx...."],
	# the courtyard
	["xx...b.#.b...xx",
	".....b...b.....",
	"..##.......##..",
	"..#..~~.~~..#..",
	".....~...~.....",
	"bb.....x.....bb",
	"bb..#..x..#..bb"],
	# the slalom
	["..~~...#...~~..",
	"..~............",
	"......xx...###.",
	".bb............",
	".bb..#...bb....",
	".....#...bb..x.",
	"..x..........x."],
	# the thicket
	["bb..#.bbb.#..bb",
	"bb....bbb....bb",
	"...x.......x...",
	"...x..~~~..x...",
	".#...........#.",
	".#..bb...bb..#.",
	"....bb.#.bb...."],
	# the quarry
	["...xx.~~~.xx...",
	"...............",
	".##..#...#..##.",
	"..#....b....#..",
	"......bbb......",
	"x..#.......#..x",
	"x....bx.xb....x"],
]
## What the pools and the cover are on every planet
const POOLS := {"pebble": "dust", "glacia": "ice water", "mycelia": "slime", "aquora": "the sea", "verdis": "a pond", "ferrum": "lava",
	"voltara": "a charged pool", "solara": "molten light", "sun": "fire"}

var t := PackedByteArray()
var hp := PackedFloat32Array()
var grid := AStarGrid2D.new()
var plan := 0


func setup(which: int) -> void:
	plan = posmod(which, PLANS.size())
	t.resize(W * H)
	hp.resize(W * H)
	grid.region = Rect2i(0, 0, W, H)
	grid.cell_size = Vector2(TILE, TILE)
	grid.offset = Vector2(-(W - 1) * 0.5 * TILE, -(H - 1) * 0.5 * TILE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var rows: Array = PLANS[plan]
	for y in H:
		for x in W:
			var k := FREE
			# (the row across the middle is its own mirror image: its left half counts)
			var low := y > H / 2 or (y == H / 2 and x <= W / 2)
			var q := Vector2i(x, y - H / 2) if low else Vector2i(W - 1 - x, H / 2 - y)
			var c := str(rows[q.y])[q.x] if q.y < rows.size() else "."
			match c:
				"#":
					k = WALL
				"x":
					k = COVER
				"b":
					k = BUSH
				"~":
					k = POOL
			put(Vector2i(x, y), k)


func put(c: Vector2i, k: int) -> void:
	var i := c.y * W + c.x
	t[i] = k
	hp[i] = COVER_HP if k == COVER else 0.0
	grid.set_point_solid(c, k in [WALL, COVER, POOL])


static func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H


func at(c: Vector2i) -> int:
	return t[c.y * W + c.x] if inside(c) else WALL


static func cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE + W * 0.5), floori(p.y / TILE + H * 0.5))


static func middle(c: Vector2i) -> Vector2:
	return Vector2((c.x - (W - 1) * 0.5) * TILE, (c.y - (H - 1) * 0.5) * TILE)


func kind(p: Vector2) -> int:
	return at(cell(p))


## Nobody walks here
func solid(c: Vector2i) -> bool:
	return at(c) in [WALL, COVER, POOL]


## No shot goes through here
func opaque(c: Vector2i) -> bool:
	return at(c) in [WALL, COVER]


## The first tile between a and b that stops a shot ((-1, -1) = none)
func first_stop(a: Vector2, b: Vector2) -> Vector2i:
	var d := b - a
	var c := cell(a)
	var e := cell(b)
	var step := Vector2i(1 if d.x > 0.0 else -1, 1 if d.y > 0.0 else -1)
	var tx := INF
	var ty := INF
	var dx := INF
	var dy := INF
	if absf(d.x) > 0.0001:
		dx = TILE / absf(d.x)
		tx = absf((middle(c).x + step.x * TILE * 0.5 - a.x) / d.x)
	if absf(d.y) > 0.0001:
		dy = TILE / absf(d.y)
		ty = absf((middle(c).y + step.y * TILE * 0.5 - a.y) / d.y)
	for i in W + H + 2:
		if opaque(c):
			return c
		if c == e:
			break
		if tx < ty:
			if tx > 1.0:
				break
			tx += dx
			c.x += step.x
		else:
			if ty > 1.0:
				break
			ty += dy
			c.y += step.y
	return Vector2i(-1, -1)


## Can one shoot from a to b? wide: half the width of the shot
func clear(a: Vector2, b: Vector2, wide := 0.0) -> bool:
	if wide <= 0.0:
		return first_stop(a, b).x < 0
	var s := (b - a).orthogonal().normalized() * wide
	return first_stop(a + s, b + s).x < 0 and first_stop(a - s, b - s).x < 0


## Can a creature (radius r) walk straight from a to b?
func walk_clear(a: Vector2, b: Vector2, r: float) -> bool:
	var n := ceili(a.distance_to(b) / 0.4)
	for i in n + 1:
		var p := a.lerp(b, i / float(maxi(n, 1)))
		for q: Vector2 in [Vector2(r, r), Vector2(-r, r), Vector2(r, -r), Vector2(-r, -r)]:
			if solid(cell(p + q * 0.8)):
				return false
	return true


## Moves a creature of radius r from p by d; it slides along what is in the way
func slide(p: Vector2, d: Vector2, r: float) -> Vector2:
	var n := maxi(1, ceili(d.length() / 0.3))
	for i in n:
		p = push_out(p + d / n, r)
	return p


## Something is in the way of dir: to which side is it shorter around it? (ZERO = too far)
func around(p: Vector2, dir: Vector2, r: float) -> Vector2:
	var side := dir.orthogonal()
	for i in range(1, 13):
		for s: Vector2 in [side, -side]:
			var q := p + s * i * 0.14
			if walk_clear(p, q, r) and walk_clear(q, q + dir * 0.9, r):
				return s
	return Vector2.ZERO


func push_out(p: Vector2, r: float) -> Vector2:
	var lim := Vector2(W, H) * TILE * 0.5 - Vector2(r, r)
	p = p.clamp(-lim, lim)
	var c := cell(p)
	for y in range(c.y - 1, c.y + 2):
		for x in range(c.x - 1, c.x + 2):
			var q := Vector2i(x, y)
			if not inside(q) or not solid(q):
				continue
			var m := middle(q)
			var near := p.clamp(m - Vector2.ONE * TILE * 0.5, m + Vector2.ONE * TILE * 0.5)
			var off := p - near
			var l := off.length()
			if l < 0.0001:
				# (inside the block: out through the nearest free side)
				var best := INF
				var to := p
				for s: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if inside(q + s) and not solid(q + s):
						var e := p
						if s.x != 0:
							e.x = m.x + s.x * (TILE * 0.5 + r)
						else:
							e.y = m.y + s.y * (TILE * 0.5 + r)
						if e.distance_to(p) < best:
							best = e.distance_to(p)
							to = e
				p = to
			elif l < r:
				p = near + off / l * r
	return p.clamp(-lim, lim)


## The nearest place to p where a creature can stand
func free_near(p: Vector2, r: float) -> Vector2:
	var c := cell(p).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	if not solid(c):
		return push_out(p, r)
	var best := INF
	var out := p
	for y in H:
		for x in W:
			var q := Vector2i(x, y)
			if not solid(q):
				var d := middle(q).distance_squared_to(p)
				if d < best:
					best = d
					out = middle(q)
	return out


## The way from a to b over the tiles (straightened), without a itself
func way(a: Vector2, b: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if walk_clear(a, b, r):
		out.append(b)
		return out
	var ca := cell(free_near(a, r)).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var cb := cell(free_near(b, r)).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var ids := grid.get_id_path(ca, cb, true)
	var at_p := a
	var i := 0
	while i < ids.size():
		var j := ids.size() - 1
		while j > i and not walk_clear(at_p, middle(ids[j]), r):
			j -= 1
		at_p = middle(ids[j])
		out.append(at_p)
		i = j + 1
	return out


## Is somebody at p hidden in a bush?
func bushy(p: Vector2) -> bool:
	return kind(p) == BUSH
