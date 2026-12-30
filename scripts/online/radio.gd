class_name Radio
extends Node
## (Dec 30) THE RADIO - the only part of the game that is online: friends, torches and friendly fights.
##
## Planets, creatures, films and sounds stay in the game on this computer. What travels is a few hundred
## bytes: your call sign, how far you are, the recipe of a creature (its elements, animals and level) and
## the team you leave behind. There are no passwords, no e-mail and no chat - only six ready-made messages.
## Without a connection the game is the same as before; torches that burn keep burning.
##
## The server (folder server/) is told to the game by the website (online.json), so it can move without a
## new version of the game. What a player has is kept in the saved game (Game.online). Everything that comes
## from outside goes through _friend(), unit_in() and _word() before the game uses it.

const SITE := "https://codosaurus2008.github.io/EINF_GAME/"
const CONFIG := SITE + "online.json"
const CACHE := "user://radio.json"

const TORCH_BONUS := 0.03           # every torch on your ship makes a fusion 3 % more likely ...
const MAX_TORCHES := 5              # ... and five of them count
const TEAM := 5                     # creatures in a friendly fight

## the ready-made messages
const SIGNALS := ["Hello from my ship!", "Thank you for the torch!", "Light a torch for me, please", "Good luck out there!",
	"Come and fight my team!", "What a creature you have!"]
## a friendship grows with every torch and every day's first fight: [points, name, shards for both (Orders.day_pay)]
const RANKS := [[0, "Contact", 0], [3, "Pen pal", 10], [8, "Crewmate", 18], [18, "Comrade", 30], [40, "Old friend", 50], [80, "Family", 80]]

const ERRORS := {
	"you": "That is your own code.", "no_such_code": "Nobody has this code.", "already": "You are friends already.",
	"waiting": "Asked already - now it is up to them.", "full": "The list is full.", "slow_down": "Too fast - wait a moment.",
	"burning": "Your torch still burns there.", "no_army": "They have not left a team yet.", "name": "A call sign needs 2 to 16 letters.",
	"army": "This team could not be sent.", "who": "The radio does not know you any more.",
}

signal updated                          # something new to show (FriendsScreen)
signal news(title: String, text: String)

static var me: Radio = null

var server := ""
var newest := ""                        # the newest version of the game on the website
var state := "off"                      # off (no call sign yet), silent (no server yet), calling, on, lost
var watched := false                    # the friends' page is open: ask more often
var _wait := 2.0
var _fails := 0
var _busy := 0
var _syncing := false


func _enter_tree() -> void:
	me = self
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	if me == self:
		me = null


func _ready() -> void:
	Game.user_switched.connect(_other_player)
	var test := OS.get_environment("SUNWARD_RADIO")
	if test != "":
		server = test
	elif FileAccess.file_exists(CACHE):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(CACHE))
		if typeof(d) == TYPE_DICTIONARY:
			server = _address(d.get("server", ""))
	_other_player()
	if not Game.autotest:
		_ask_site()


# ------------------------------------------------------------------ what is saved
static func st() -> Dictionary:
	var o := Game.online
	for k: String in ["friends", "asks", "asked", "torches"]:
		if typeof(o.get(k)) != TYPE_ARRAY:
			o[k] = []
	if typeof(o.get("paid")) != TYPE_DICTIONARY:
		o["paid"] = {}
	return o


## Do you have a call sign?
static func joined() -> bool:
	return str(Game.online.get("token", "")).length() == 64


static func friends() -> Array:
	return st()["friends"]


static func friend(code: String) -> Dictionary:
	for f: Dictionary in friends():
		if str(f["code"]) == code:
			return f
	return {}


## The torches that burn on your ship: [{"name", "end"}]
static func torches() -> Array:
	return (st()["torches"] as Array).filter(func(q: Variant) -> bool: return typeof(q) == TYPE_DICTIONARY and float(q.get("end", 0.0)) > Game.now())


## What the torches add to the chance of a fusion or a hybrid
static func bonus() -> float:
	return TORCH_BONUS * mini(MAX_TORCHES, torches().size()) if joined() else 0.0


static func bonus_text() -> String:
	var n := mini(MAX_TORCHES, torches().size())
	return "" if n == 0 or not joined() else "+%d %% from %d torch%s" % [int(round(bonus() * 100.0)), n, "" if n == 1 else "es"]


static func rank(points: int) -> int:
	var r := 0
	for i in RANKS.size():
		if points >= int(RANKS[i][0]):
			r = i
	return r


## The creature your friends see beside your name: the strongest one
static func face() -> Dictionary:
	var best := {}
	for u: Dictionary in Game.units:
		if best.is_empty() or Game.unit_value(u) > Game.unit_value(best):
			best = u
	return best


# ------------------------------------------------------------------ creatures on their way
## The recipe of a creature: its elements, its animals, its level
static func unit_out(u: Dictionary) -> Dictionary:
	var o := {"id": maxi(0, int(u.get("id", 0))), "name": str(u.get("name", "?")), "species": u["species"], "lvl": Game.level(u)}
	if (u["species"] as Array).size() > 1:
		o["parts"] = CreatureSpecies.parts_of(u)
	if not (u.get("traits", []) as Array).is_empty():
		o["traits"] = u["traits"]
	if u.get("legend", false):
		o["legend"] = true
	return o


## A creature from outside, built again from what this game knows ({} = it cannot be one)
static func unit_in(v: Variant, id: int) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY or typeof(v.get("species")) != TYPE_ARRAY:
		return {}
	var els: Array = []
	for s: Variant in v["species"]:
		var e := str(s)
		if e != "sun" and str(Game.planet(Game.planet_index(e))["id"]) == e and not els.has(e):
			els.append(e)
	if els.is_empty():
		return {}
	var u := Game.temp_unit(els.slice(0, Game.MAX_ELEMENTS), _word(v.get("name", "?"), 16), clampi(_int(v.get("lvl", 1)), 1, 30), id)
	if els.size() > 1:
		var p: Variant = v.get("parts")
		var o := {}
		if typeof(p) == TYPE_DICTIONARY:
			for k: String in ["body", "head", "wings", "tail"]:
				var part := str(p.get(k, ""))
				o[k] = part if _part_ok(part) else ""
		if str(o.get("body", "")) != "" and str(o.get("head", "")) != "":
			u["parts"] = o
	if typeof(v.get("traits")) == TYPE_ARRAY:
		var tr := CatchTraits.merge(v["traits"], [])
		if not tr.is_empty():
			u["traits"] = tr
	if v.get("legend") == true:
		u["legend"] = true
	return u


## A body part exactly as the species of the planets have them (also its size)
static func _part_ok(part: String) -> bool:
	for p: String in CreatureSpecies.ALL:
		for q: String in (CreatureSpecies.ALL[p]["parts"] as Dictionary).values():
			if q != "" and (q == part or q.get_slice("*", 0) == part):
				return true
	return false


static func _int(v: Variant) -> int:
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) else 0


## Text from outside: one short line without control characters
static func _word(v: Variant, n: int) -> String:
	var s := ""
	for c: String in str(v).left(80):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127 and not (c in ["[", "]", "%", "\u202e", "\u202d", "\u200f"]):
			s += c
	return s.strip_edges().left(n)


static func _friend(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var code := clean_code(str(v.get("code", "")))
	if code.length() != 8:
		return {}
	return {"code": code, "name": _word(v.get("name", "?"), 16), "seen": Game.now() - maxi(0, _int(v.get("ago", 0))),
		"freed": clampi(_int(v.get("freed", 0)), 0, Game.SUN), "crew": clampi(_int(v.get("crew", 0)), 0, 999), "army": v.get("army") == true,
		"points": maxi(0, _int(v.get("points", 0))), "lit": Game.now() + clampi(_int(v.get("lit", 0)), 0, 86400) if _int(v.get("lit", 0)) > 0 else 0.0,
		"wins": maxi(0, _int(v.get("wins", 0))), "losses": maxi(0, _int(v.get("losses", 0))),
		"face": v.get("face") if typeof(v.get("face")) == TYPE_DICTIONARY else {}}


static func clean_code(s: String) -> String:
	var o := ""
	for c: String in s.to_upper():
		if (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"):
			o += c
	return o.left(8)


static func show_code(s: String) -> String:
	return s.left(4) + "-" + s.substr(4)


# ------------------------------------------------------------------ calling the server
static func _address(v: Variant) -> String:
	var s := str(v).strip_edges().trim_suffix("/")
	return s if s.begins_with("https://") and s.length() < 200 else ""


func _other_player() -> void:
	_fails = 0
	_wait = 1.0
	state = "off" if not joined() else ("silent" if server == "" else "calling")
	updated.emit()


func _process(delta: float) -> void:
	if not joined() or Game.autotest:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = 20.0 if watched else 120.0
		if server == "":
			_ask_site()
		else:
			sync()


## The website says where the server is and which version of the game is the newest
func _ask_site() -> void:
	if OS.get_environment("SUNWARD_RADIO") != "":
		return
	var h := HTTPRequest.new()
	h.timeout = 12.0
	h.use_threads = true
	h.body_size_limit = 16384
	add_child(h)
	h.request_completed.connect(func(res: int, code: int, _hd: PackedStringArray, body: PackedByteArray) -> void:
		h.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var d: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(d) != TYPE_DICTIONARY:
			return
		newest = _word(d.get("version", ""), 12)
		var a := _address(d.get("server", ""))
		if a != server and a != "":
			server = a
			var f := FileAccess.open(CACHE, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify({"server": server}))
			_wait = 0.0
		if joined() and server != "" and state == "silent":
			state = "calling"
		updated.emit())
	if h.request(CONFIG) != OK:
		h.queue_free()


## Is there a newer version on the website? ("" = no). Not when the game runs from the Godot editor
func update() -> String:
	if newest == "" or OS.has_feature("editor"):
		return ""
	var a := newest.split(".")
	var b := str(ProjectSettings.get_setting("application/config/version", "0")).split(".")
	for i in 3:
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return newest if x > y else ""
	return ""


## One question to the server. done(answer): {"ok": true ...} or {"error": what, "text": for the player}
func ask(op: String, more: Dictionary, done: Callable = Callable()) -> void:
	var who := Game.user_id
	var finish := func(d: Dictionary) -> void:
		if d.has("error"):
			d["text"] = str(ERRORS.get(str(d["error"]), "No answer from the radio - try again."))
		if done.is_valid() and Game.user_id == who:
			done.call(d)
	if server == "":
		finish.call({"error": "silent"})
		return
	var h := HTTPRequest.new()
	h.timeout = 12.0
	h.use_threads = true
	h.body_size_limit = 262144
	add_child(h)
	_busy += 1
	h.request_completed.connect(func(res: int, code: int, _hd: PackedStringArray, body: PackedByteArray) -> void:
		h.queue_free()
		_busy -= 1
		if Game.user_id != who:
			return
		if res != HTTPRequest.RESULT_SUCCESS:
			_fails += 1
			state = "lost" if joined() else "off"
			_wait = maxf(_wait, minf(300.0, 15.0 * pow(2.0, _fails)))
			finish.call({"error": "lost"})
			updated.emit()
			return
		_fails = 0
		var d: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(d) != TYPE_DICTIONARY:
			d = {"error": "lost"}
		if code == 401 and op != "join":
			# (the server has forgotten this call sign: a new one can be made)
			Game.online = {}
			Game.save_game()
			state = "off"
		elif code != 200 and not (d as Dictionary).has("error"):
			d["error"] = "lost"
		elif joined():
			state = "on"
		finish.call(d)
		updated.emit())
	var o := more.duplicate()
	o["op"] = op
	var hd := PackedStringArray(["Content-Type: application/json"])
	if joined():
		hd.append("Authorization: Bearer " + str(Game.online["token"]))
	if h.request(server + "/api", hd, HTTPClient.METHOD_POST, JSON.stringify(o)) != OK:
		h.queue_free()
		_busy -= 1
		finish.call({"error": "lost"})


## A call sign: from now on friends can find you
func join(call_sign: String, done: Callable) -> void:
	ask("join", {"name": call_sign}, func(d: Dictionary) -> void:
		if not d.has("error"):
			Game.online = {"code": clean_code(str(d.get("code", ""))), "token": str(d.get("token", "")), "name": _word(d.get("name", call_sign), 16)}
			Game.save_game()
			sync()
		done.call(d))


## "Here I am, what is new?"
func sync() -> void:
	if not joined() or _syncing:
		return
	_syncing = true
	var fc := face()
	ask("sync", {"got": int(Game.online.get("got", 0)), "me": {"name": str(Game.online.get("name", "")), "freed": Game.conquered, "crew": Game.units.size(),
		"face": unit_out(fc) if not fc.is_empty() else {}}}, func(d: Dictionary) -> void:
			if not d.has("error"):
				_take(d))
	get_tree().create_timer(1.5).timeout.connect(func() -> void: _syncing = false)


func _take(d: Dictionary) -> void:
	var o := st()
	for k: String in ["friends", "asks", "asked"]:
		var l: Array = []
		if typeof(d.get(k)) == TYPE_ARRAY:
			for v: Variant in (d[k] as Array).slice(0, 60):
				var f := _friend(v)
				if not f.is_empty():
					l.append(f)
		o[k] = l
	var tl: Array = []
	if typeof(d.get("torches")) == TYPE_ARRAY:
		for v2: Variant in (d["torches"] as Array).slice(0, 60):
			if typeof(v2) == TYPE_DICTIONARY:
				tl.append({"name": _word(v2.get("name", "?"), 16), "end": Game.now() + clampi(_int(v2.get("left", 0)), 0, 86400)})
	o["torches"] = tl
	o["army"] = d.get("army") == true
	if typeof(d.get("events")) == TYPE_ARRAY:
		for e: Variant in (d["events"] as Array).slice(0, 30):
			if typeof(e) == TYPE_DICTIONARY and _int(e.get("id", 0)) > int(o.get("got", 0)):
				o["got"] = _int(e["id"])
				_event(e)
	_ranks()
	Game.save_game()
	Game.changed.emit()
	updated.emit()


func _event(e: Dictionary) -> void:
	var nm := _word(e.get("name", "?"), 16)
	var n := _int(e.get("n", 0))
	match str(e.get("kind", "")):
		"ask":
			news.emit("%s wants to be your friend" % nm, "Answer on the page Friends")
		"friend":
			news.emit("%s is your friend now" % nm, "Light a torch on each other's ships")
		"torch":
			news.emit("%s lit a torch on your ship" % nm, bonus_text() + " for fusions and hybrids" if bonus_text() != "" else "It burns for a day")
		"signal":
			news.emit("Message from %s" % nm, str(SIGNALS[clampi(n, 0, SIGNALS.size() - 1)]))
		"duel":
			news.emit("%s fought your team" % nm, "They won this time" if n == 1 else "Your team held its ground!")


## A friendship has reached a new rank: shards for it, once
func _ranks() -> void:
	var paid: Dictionary = st()["paid"]
	for f: Dictionary in friends():
		var r := rank(int(f["points"]))
		var had := int(paid.get(str(f["code"]), 0))
		if r <= had:
			continue
		var pay := 0
		for i in range(had + 1, r + 1):
			pay += Orders.day_pay(int(RANKS[i][2]))
		paid[str(f["code"])] = r
		Game.shards += pay
		news.emit("%s: %s" % [f["name"], RANKS[r][1]], "Your friendship has grown  ·  +%d shards" % pay)


# ------------------------------------------------------------------ what you can do for friends
func light(code: String, done: Callable) -> void:
	ask("torch", {"code": code}, func(d: Dictionary) -> void:
		var f := friend(code)
		if not f.is_empty() and (not d.has("error") or str(d["error"]) == "burning"):
			f["lit"] = Game.now() + clampi(_int(d.get("left", 0)), 0, 86400)
			f["points"] = maxi(int(f["points"]), _int(d.get("points", 0)))
			if not d.has("error"):
				Orders.event("torch", {})
			_ranks()
			Game.save_game()
		done.call(d))


## The team you leave behind: [[creature, Vector2i cell] ...]
func leave_team(team: Array, done: Callable) -> void:
	var l: Array = []
	for w: Array in team:
		var o := unit_out(w[0])
		o["cell"] = [int(w[1].x), int(w[1].y)]
		l.append(o)
	ask("army", {"army": l}, func(d: Dictionary) -> void:
		if not d.has("error"):
			st()["army"] = true
			Game.save_game()
		done.call(d))


## The end of a friendly fight. done(shards, points): the first win against a friend every day pays
func fought(code: String, won: bool, done: Callable) -> void:
	ask("duel", {"code": code, "won": won}, func(d: Dictionary) -> void:
		var pay := 0
		if not d.has("error"):
			var f := friend(code)
			if not f.is_empty():
				f["points"] = maxi(int(f["points"]), _int(d.get("points", 0)))
				if won:
					f["wins"] = int(f["wins"]) + 1
			if d.get("first_win") == true:
				pay = Orders.day_pay(8)
				Game.shards += pay
				Orders.event("friendly", {})
			_ranks()
			Game.save_game()
			Game.changed.emit()
		done.call(pay, d.get("first") == true and not d.has("error"), d))


## Deletes everything the server knows about you
func leave(done: Callable) -> void:
	ask("leave", {}, func(d: Dictionary) -> void:
		if not d.has("error"):
			Game.online = {}
			Game.save_game()
			state = "off"
		done.call(d))
