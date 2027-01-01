class_name Orders
## (Dec 25) WORK FOR THE CREW - everything that gives shards besides the mines and the battles:
##   the ration card     one stamp for every day you come back (seven boxes, the seventh is the big one;
##                       a missed day costs nothing, the card just waits)
##   the day's orders    three a day: an easy one, a harder one and a hard one
##   wanted              every planet's five hardest animals, paid once each
##   the programme       long-term goals in steps; it begins with the first steps of a new player
## The game reports what happens with Orders.event(); counting is done here. What is finished waits on
## the board (OrdersBoard) until you collect it. Everything is kept in Game.orders (saved).

const CARD_PAY := [8, 10, 12, 14, 17, 20, 40]
const DAY_GROWTH := 1.4            # the ration card and the day's orders pay more with every freed planet
const WANTED_PAY := [30, 24, 19, 15, 12]
const WANTED_GROWTH := 1.6         # ... and wanted animals with every planet further in

## the day's orders: [id, what to do (%d = how many), counter, how many, pay, needs]
const EASY := [
	["catch", "Catch %d animals", "caught", 4, 6, ""],
	["scan", "Scan %d new species", "scan", 2, 6, "scan"],
	["ride", "Ride %d m on an animal", "ride", 250, 6, ""],
	["feed", "Feed your creatures %d times", "feed", 3, 6, ""],
	["mine", "Empty a shard mine", "mine", 1, 6, "mine"],
	["land", "Land on %d planets", "landed", 2, 6, "two"],
	["fuse", "Start a fusion", "fuse", 1, 6, ""],
	["torch", "Light a torch for a friend", "torch", 1, 6, "friend"],
]
const MEDIUM := [
	["fly", "Catch %d animals that fly", "flying", 2, 12, ""],
	["far", "Catch an animal from more than 18 m away", "far", 1, 12, ""],
	["run", "Catch %d animals on the run", "run", 2, 12, ""],
	["tough", "Catch an animal that needs two orbs or more", "tough", 1, 12, ""],
	["won", "Win %d combats against the Umbra", "combat", 2, 12, "umbra"],
	["fused", "Make a fusion that works", "fused", 1, 12, ""],
	["fish", "Catch %d animals in the water", "fish", 2, 12, "aquora"],
	["level", "Bring a creature to a new level", "levels", 1, 12, ""],
	["kinds", "Catch %d different species", "kinds", 4, 12, ""],
	["friendly", "Win a fight against a friend's team", "friendly", 1, 12, "team"],
]
const HARD := [
	["danger", "Catch %d dangerous animals", "danger", 2, 20, ""],
	["tough3", "Catch an animal that needs three orbs", "tough3", 1, 20, ""],
	["surv", "Be outside when a disaster strikes - and live", "survived", 1, 20, ""],
	["far2", "Catch %d animals from more than 25 m away", "far25", 2, 20, ""],
	["nerves", "Catch an animal while it attacks you", "nerves", 1, 20, ""],
	["many", "Catch %d animals", "caught", 10, 20, ""],
]

## the first steps of a new player, one after the other: [text, counter, how many, pay]
const START := [
	["Learn to fight: Training ground on Pebble (click Pebble on the map)", "trained", 1, 5],
	["Land on Pebble: click it on the map, then Land", "landed", 1, 5],
	["Scan an animal: look at it, press 2", "scan", 1, 5],
	["Catch 3 animals: look at one, throw an orb with 1", "caught", 3, 10],
	["Fuse them into a creature: 0 at the capsule", "fuse", 1, 6],
	["Fly up and crack your creature's pod open", "pods", 1, 10],
	["Buy a shard mine for Pebble and set it up there", "built", 1, 10],
	["Feed a creature up to level 2", "best_level", 2, 6],
	["Free Glacia from the Umbra", "freed", 1, 20],
	["Carry 3 different animals of one planet up and make its armour (Armoury)", "gear", 1, 15],
	["Bring two creatures of different elements to level 4 and breed them", "breed", 1, 25],
]

## the long-term programme: [title, counter, steps, how the step is said]
const PROGRAMME := [
	["Quick hands", "caught", [10, 40, 120, 300, 800], "Catch %d animals"],
	["Field biology", "scan", [8, 25, 60, 110, 180], "Scan %d species"],
	["Danger money", "danger", [1, 8, 30, 90, 200], "Catch %d dangerous animals"],
	["Out of the air", "flying", [3, 15, 50, 120, 300], "Catch %d flying animals"],
	["Marksman", "far", [1, 10, 40, 120, 300], "Catch %d animals from more than 18 m"],
	["Fusion", "fused", [1, 5, 15, 40, 80], "Make %d fusions that work"],
	["Hybreeding", "best_elements", [2, 3, 4], "Hatch a creature with %d elements"],
	["Feeding time", "best_level", [3, 5, 7, 9, 10], "Bring a creature to level %d"],
	["All worlds", "worlds", [2, 4, 6, 8], "Have creatures from %d planets"],
	["Four in one", "quads", [1, 3, 5, 8], "Have %d creatures with four elements"],
	["Armourer", "gear", [1, 3, 5, 8], "Make %d pieces of armour"],
	["Liberation", "freed", [2, 4, 6, 8], "Free %d planets"],
	["Mining", "mines", [2, 4, 6, 8], "Set up mines on %d planets"],
	["Long ride", "ride", [500, 3000, 10000, 30000], "Ride %d m"],
	["Weatherproof", "survived", [1, 5, 15, 40], "Be out in %d disasters and live"],
	["Come back", "days", [7, 21, 50, 100], "Play on %d days"],
	["Torchbearer", "torch", [3, 15, 50, 150], "Light %d torches for friends"],
]
const STEP_PAY := [10, 25, 60, 140, 300]

static var _news: Array = []           # finished just now: [title, pay] (shown by the screens)


static func st() -> Dictionary:
	var o := Game.orders
	for k: String in ["counts", "paid", "wanted"]:
		if typeof(o.get(k)) != TYPE_DICTIONARY:
			o[k] = {}
	if typeof(o.get("daily")) != TYPE_ARRAY:
		o["daily"] = []
	# (Jan 1: two new first steps; whoever was on his way goes on where he was)
	if int(o.get("steps_v", 1)) < 2:
		o["steps_v"] = 2
		var was := int((o["paid"] as Dictionary).get("start", 0))
		if was > 0:
			(o["paid"] as Dictionary)["start"] = was + 1 if was < 9 else START.size()
	return o


static func today() -> String:
	return Time.get_date_string_from_system()


static func count(what: String) -> int:
	match what:
		"freed":
			return Game.conquered
		"scan":
			var n := 0
			for pid: String in Game.planet_dev:
				for f: Variant in (Game.planet_dev[pid] as Dictionary).get("found", []):
					if str(f).begins_with("animal:"):
						n += 1
			return n
		"mines":
			var m := 0
			for pid2: String in Game.planet_dev:
				if not Game.mine_of(pid2).is_empty():
					m += 1
			return m
		"best_level":
			var b := 1
			for u: Dictionary in Game.units:
				b = maxi(b, Game.level(u))
			return b
		"gear":
			return Game.gear.size()
		"worlds":
			var wl := {}
			for u3: Dictionary in Game.units:
				for el in u3["species"]:
					wl[str(el)] = true
			return wl.size()
		"quads":
			return Game.units.filter(func(u4: Dictionary) -> bool: return Game.elements(u4) >= 4).size()
		"best_elements":
			var e := 1
			for u2: Dictionary in Game.units:
				e = maxi(e, Game.elements(u2))
			return e
	return int((st()["counts"] as Dictionary).get(what, 0))


## Something happened: counts it for everything it matters to
static func event(kind: String, d: Dictionary) -> void:
	new_day()
	var add := {}
	match kind:
		"caught":
			add["caught"] = 1
			for k: String in ["danger", "flying", "fish", "run", "nerves"]:
				if bool(d.get(k, false)):
					add[k] = 1
			var dist := float(d.get("dist", 0.0))
			if dist > 18.0:
				add["far"] = 1
			if dist > 25.0:
				add["far25"] = 1
			var need := int(d.get("orbs", 1))
			if need >= 2:
				add["tough"] = 1
			if need >= 3:
				add["tough3"] = 1
			var id := str(d.get("id", ""))
			var kinds: Array = st().get("kinds", [])
			if not kinds.has(id):
				kinds.append(id)
				add["kinds"] = 1
			st()["kinds"] = kinds
			var w: Dictionary = st()["wanted"]
			if is_wanted(str(d.get("pid", "")), id) and int(w.get(id, 0)) == 0:
				w[id] = 1
				_tell("Wanted: %s" % str(AnimalTraits.of(id)["name"]), wanted_pay(str(d["pid"]), id))
		"fused":
			if bool(d.get("ok", false)):
				add["fused"] = 1
		"level":
			add["levels"] = 1
		"freed", "hatched", "built":
			add[kind] = 1
		_:
			add[kind] = int(d.get("n", 1))
	var c: Dictionary = st()["counts"]
	for k2: String in add:
		c[k2] = int(c.get(k2, 0)) + int(add[k2])
	for q: Dictionary in st()["daily"]:
		var cn := str(q["count"])
		if not bool(q["done"]) and add.has(cn):
			q["have"] = mini(int(q["goal"]), int(q["have"]) + int(add[cn]))
			if int(q["have"]) >= int(q["goal"]):
				q["done"] = true
				_tell(str(q["text"]), int(q["pay"]))
	# the first steps and the programme
	var ready := _open_goals()
	# (a crew from before the board existed: what it has reached already is not news)
	if not st().has("told"):
		st()["told"] = ready.map(func(g: Array) -> String: return str(g[0]))
	var known: Array = st()["told"]
	for g: Array in ready:
		if not known.has(g[0]):
			known.append(g[0])
			_tell(str(g[1]), int(g[2]))
	st()["told"] = known


static func _tell(title: String, pay: int) -> void:
	_news.append([title, pay])


## What was finished since the last call: [[title, shards] ...]
static func news() -> Array:
	var out := _news
	_news = []
	return out


## The goals that are reached and not collected: [key, title, pay]
static func _open_goals() -> Array:
	var out: Array = []
	var s := start_step()
	if s < START.size() and count(str(START[s][1])) >= int(START[s][2]):
		out.append(["start:%d" % s, str(START[s][0]).get_slice(":", 0), int(START[s][3])])
	for p: Array in PROGRAMME:
		var i := step_of(str(p[1]))
		if i < (p[2] as Array).size() and count(str(p[1])) >= int(p[2][i]):
			out.append(["prog:%s:%d" % [p[1], i], "%s: %s" % [p[0], say(str(p[3]), int(p[2][i]))], int(STEP_PAY[i])])
	return out


# ------------------------------------------------------------------ a new day
static func new_day() -> void:
	var o := st()
	if str(o.get("day", "")) == today():
		return
	o["day"] = today()
	var c: Dictionary = o["counts"]
	c["days"] = int(c.get("days", 0)) + 1
	o["kinds"] = []
	var r := RandomNumberGenerator.new()
	r.seed = hash(today() + Game.user_id)
	var list: Array = []
	for pool: Array in [EASY, MEDIUM, HARD]:
		var can := pool.filter(func(q: Array) -> bool: return _possible(str(q[5])))
		# (not the same as yesterday)
		var old: Array = (o.get("daily", []) as Array).map(func(q: Dictionary) -> String: return str(q["id"]))
		var fresh := can.filter(func(q: Array) -> bool: return not old.has(str(q[0])))
		var pick: Array = (fresh if not fresh.is_empty() else can)[r.randi() % maxi(1, (fresh if not fresh.is_empty() else can).size())]
		var goal := int(pick[3])
		list.append({"id": pick[0], "text": (str(pick[1]) % goal) if str(pick[1]).contains("%d") else str(pick[1]), "count": pick[2],
			"goal": goal, "have": 0, "pay": day_pay(int(pick[4])), "done": false, "paid": false})
	o["daily"] = list


static func _possible(need: String) -> bool:
	match need:
		"mine":
			return count("mines") > 0
		"two":
			return Game.conquered >= 1
		"umbra":
			return Game.conquered < Game.SUN
		"friend":
			return Radio.joined() and not Radio.friends().is_empty()
		"team":
			return Radio.joined() and Radio.friends().any(func(f: Dictionary) -> bool: return bool(f["army"]))
		"aquora":
			return Game.conquered >= 3
		"scan":
			for n in mini(Game.conquered, Game.SUN - 1) + 1:
				var g: Array = Game.guide_progress(str(Game.planet(n)["id"]))
				if int(g[1]) - int(g[0]) >= 2:
					return true
			return false
	return true


static func day_pay(base: int) -> int:
	return _round(base * pow(DAY_GROWTH, float(mini(Game.conquered, 8))))


static func _round(v: float) -> int:
	if v < 30.0:
		return int(round(v))
	if v < 200.0:
		return int(round(v / 5.0)) * 5
	return int(round(v / 10.0)) * 10


# ------------------------------------------------------------------ the ration card
## Can today's box be stamped?
static func card_ready() -> bool:
	return str(st().get("card_day", "")) != today()


## Boxes stamped on the card that lies on the table (0 .. 6)
static func card_at() -> int:
	return int(st().get("card", 0)) % CARD_PAY.size()


static func stamp_card() -> int:
	if not card_ready():
		return 0
	new_day()
	var pay := day_pay(int(CARD_PAY[card_at()]))
	st()["card"] = int(st().get("card", 0)) + 1
	st()["card_day"] = today()
	_pay(pay)
	return pay


# ------------------------------------------------------------------ wanted animals
static func wanted_on(pid: String) -> Array:
	return Nature.hardest(pid, WANTED_PAY.size())


static func is_wanted(pid: String, id: String) -> bool:
	return pid != "" and wanted_on(pid).has(id)


static func wanted_pay(pid: String, id: String) -> int:
	var i := wanted_on(pid).find(id)
	return 0 if i < 0 else _round(float(WANTED_PAY[i]) * pow(WANTED_GROWTH, float(Game.planet_index(pid))))


## 0 = still running about, 1 = caught (collect the reward), 2 = paid
static func wanted_state(id: String) -> int:
	return int((st()["wanted"] as Dictionary).get(id, 0))


# ------------------------------------------------------------------ first steps and programme
static func start_step() -> int:
	return START.size() if Game.dev else int((st()["paid"] as Dictionary).get("start", 0))


## "Catch 1 dangerous animal" / "Catch 8 dangerous animals"
static func say(what: String, n: int) -> String:
	var s := what % n
	if n == 1:
		s = s.replace("animals", "animal").replace("fusions that work", "fusion that works").replace("disasters", "disaster").replace("planets", "planet").replace("torches", "torch")
	return s


static func step_of(counter: String) -> int:
	return int((st()["paid"] as Dictionary).get("prog:" + counter, 0))


# ------------------------------------------------------------------ collecting
static func _pay(n: int) -> void:
	Game.shards += n
	Game.save_game()
	Game.changed.emit()


static func collect_daily(i: int) -> int:
	var q: Dictionary = st()["daily"][i]
	if not bool(q["done"]) or bool(q["paid"]):
		return 0
	q["paid"] = true
	_pay(int(q["pay"]))
	return int(q["pay"])


static func collect_wanted(pid: String, id: String) -> int:
	if wanted_state(id) != 1:
		return 0
	(st()["wanted"] as Dictionary)[id] = 2
	var n := wanted_pay(pid, id)
	_pay(n)
	return n


static func collect_start() -> int:
	var s := start_step()
	if s >= START.size() or count(str(START[s][1])) < int(START[s][2]):
		return 0
	(st()["paid"] as Dictionary)["start"] = s + 1
	_pay(int(START[s][3]))
	return int(START[s][3])


static func collect_step(k: int) -> int:
	var p: Array = PROGRAMME[k]
	var i := step_of(str(p[1]))
	if i >= (p[2] as Array).size() or count(str(p[1])) < int(p[2][i]):
		return 0
	(st()["paid"] as Dictionary)["prog:" + str(p[1])] = i + 1
	_pay(int(STEP_PAY[i]))
	return int(STEP_PAY[i])


## How many rewards wait on the board (the number on the button)
static func waiting() -> int:
	new_day()
	var n := 1 if card_ready() else 0
	for q: Dictionary in st()["daily"]:
		if bool(q["done"]) and not bool(q["paid"]):
			n += 1
	for id: String in st()["wanted"]:
		if int(st()["wanted"][id]) == 1:
			n += 1
	return n + _open_goals().size()
