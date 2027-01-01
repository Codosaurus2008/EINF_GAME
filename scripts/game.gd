extends Node
## Global game data, rules and save. Available everywhere as `Game`.
## All numbers for balancing are at the top of this file.
##
## LORE: a shadow has no light of its own. The Umbra live by standing between the worlds and the Sun, and
## they use the animals for what they can do. The animals
## of every planet have adapted to it in their own way: one element, one strength. Some got away to the
## asteroid Pebble - and would not leave your ship again. So you free one planet after the other. On a
## freed planet you catch animals and fuse three of them into a creature of its element; on the ship
## you "hybreed" them. The last fight frees the Sun.

signal changed
signal hatched(child: Dictionary)   # a hybred creature is ready
signal leveled(u: Dictionary)       # a creature changed its level (see level_up)
signal breeding_ready               # the egg in the lab is ready to hatch (sent once)
signal capsule_repaired             # a capsule repair has finished
signal genmod_done(ok: bool)        # a genmod fusion has finished (worked or not)

# ---------------------------------------------------------------- THE SOLAR SYSTEM
# n = distance step from the outside. The asteroid is n = 0, the sun is n = 8.
# Every planet = one element with one strength: how its animals have adapted to it.
const PLANETS := [
	{"id": "pebble", "name": "Pebble", "kind": "Asteroid", "species": "Cragram", "prefix": "Scrap",
		"tool": "makes do with anything", "color": Color("#b39c86"), "accent": Color("#e6c28c"), "strength": "improvise",
		"desc": "Your home: a lonely rock at the edge. The Umbra overlooked it, so the animals that got away from them came here - and would not leave your ship again."},
	{"id": "glacia", "name": "Glacia", "kind": "Ice world", "species": "Rimetusk", "prefix": "Frost",
		"tool": "armour of ice", "color": Color("#a9cbd6"), "accent": Color("#e6edee"), "strength": "frost_armor",
		"desc": "A frozen giant. The animals here grow armour of ice. Now the Umbra wear it, and the herds sit in the dark."},
	{"id": "mycelia", "name": "Mycelia", "kind": "Fungus world", "species": "Capwarden", "prefix": "Spore",
		"tool": "lives with poison", "color": Color("#8f76a8"), "accent": Color("#9fd4b8"), "strength": "poison",
		"desc": "Giant glowing mushrooms. The animals here have learned to live with poison - and the Umbra milk them for it."},
	{"id": "aquora", "name": "Aquora", "kind": "Ocean world", "species": "Tidewink", "prefix": "Tide",
		"tool": "wounds close by themselves", "color": Color("#4f7f9f"), "accent": Color("#a5d3d2"), "strength": "healing_waters",
		"desc": "One endless ocean. Nothing heals as fast as the animals of Aquora. The Umbra keep that for themselves."},
	{"id": "verdis", "name": "Verdis", "kind": "Jungle world", "species": "Stiltmane", "prefix": "Thorn",
		"tool": "nobody sees it coming", "color": Color("#6c9256"), "accent": Color("#c5d487"), "strength": "ambush",
		"desc": "A planet-wide jungle. Nobody hides as well as the animals here. Now the Umbra hunt with their tricks."},
	{"id": "ferrum", "name": "Ferrum", "kind": "Forge world", "species": "Emberfang", "prefix": "Forge",
		"tool": "hits through any armour", "color": Color("#ab6440"), "accent": Color("#dfa05a"), "strength": "heavy_shot",
		"desc": "Iron and lava. The animals here are hard as iron and hit like hammers. The Umbra put them in harness."},
	{"id": "voltara", "name": "Voltara", "kind": "Storm world", "species": "Stormcolt", "prefix": "Arc",
		"tool": "stores lightning", "color": Color("#7468a6"), "accent": Color("#ddd08a"), "strength": "chain_lightning",
		"desc": "Endless storms. The animals here keep lightning in their bodies. The Umbra tap it like a battery."},
	{"id": "solara", "name": "Solara", "kind": "Light world", "species": "Heliolion", "prefix": "Lumi",
		"tool": "keeps the light", "color": Color("#e0bf66"), "accent": Color("#f2e8d0"), "strength": "sunbeam",
		"desc": "So close to the Sun that the animals here carry its light inside them. The Umbra, who have none, take it from them day after day."},
	{"id": "sun", "name": "The Sun", "kind": "Star", "species": "Corona", "prefix": "Sol",
		"tool": "burns", "color": Color("#df8e3a"), "accent": Color("#f0dfae"), "strength": "radiance",
		"desc": "The heart of the system. It shines as it always has, but the Umbra stand before it, and every year less of its light arrives. Free it, and everybody is free."},
]
const SUN := 8
const ENEMY_NAME := "Umbra"

# Base stats of every element (a hybrid gets the average of its elements)
# cd = seconds between attacks; how far it reaches and how it moves: ArenaSim.ATTACK, ArenaSim.sheet
const SPECIES_STATS := {
	"pebble":  {"hp": 100.0, "atk": 10.0, "range": 1.2, "speed": 2.0, "cd": 1.0},
	"glacia":  {"hp": 95.0,  "atk": 7.0,  "range": 1.2, "speed": 1.6, "cd": 1.1},
	"mycelia": {"hp": 90.0,  "atk": 9.0,  "range": 3.0, "speed": 1.8, "cd": 1.2},
	"aquora":  {"hp": 100.0, "atk": 10.0, "range": 2.0, "speed": 2.2, "cd": 1.0},
	"verdis":  {"hp": 85.0,  "atk": 13.0, "range": 4.0, "speed": 2.0, "cd": 1.2},
	"ferrum":  {"hp": 130.0, "atk": 16.0, "range": 5.0, "speed": 1.4, "cd": 1.8},
	"voltara": {"hp": 80.0,  "atk": 9.0,  "range": 4.0, "speed": 2.6, "cd": 0.7},
	"solara":  {"hp": 75.0,  "atk": 14.0, "range": 6.0, "speed": 2.2, "cd": 1.1},
	"sun":     {"hp": 160.0, "atk": 14.0, "range": 7.0, "speed": 0.0, "cd": 1.0},
}


# The strengths (one per element) that always work. "fx" is what the battle does (ArenaSim), "v" how much.
# What a creature can do besides, when its dial is full: ArenaSim.POWER
const STRENGTHS := {
	"improvise":       {"name": "Improvise",       "fx": "synergy",      "v": 0.08, "desc": "+8% attack for every different element in your team"},
	"frost_armor":     {"name": "Frost Armor",     "fx": "armor",        "v": 0.25, "desc": "Takes 25% less damage"},
	"poison":          {"name": "Poison",          "fx": "poison",       "v": 0.33, "desc": "Hits poison: 33% extra damage over 3 s"},
	"healing_waters":  {"name": "Healing Waters",  "fx": "heal_ally",    "v": 0.32, "desc": "Every 3 s heals the weakest friend near it"},
	"ambush":          {"name": "Ambush",          "fx": "first_strike", "v": 2.0,  "desc": "Out of a rest or out of tall grass, its first attack hits twice as hard"},
	"heavy_shot":      {"name": "Heavy Shot",      "fx": "pierce",       "v": 0.20, "desc": "Ignores armor and deals +20% damage"},
	"chain_lightning": {"name": "Chain Lightning", "fx": "chain",        "v": 0.40, "desc": "Hits jump to one more enemy near it (40% damage)"},
	"sunbeam":         {"name": "Sunbeam",         "fx": "crit",         "v": 0.25, "desc": "25% chance for a double-damage beam"},
	"radiance":        {"name": "Radiance",        "fx": "burn",         "v": 0.28, "desc": "Hits burn: 28% extra damage over 3 s"},
}
const STRENGTH_CAPS := {"armor": 0.7, "dodge": 0.6, "crit": 0.75, "slow": 0.8}

# ---------------------------------------------------------------- LEVELS, TIERS, ELEMENTS
const MAX_ELEMENTS := 4
# (Jan 1) THE ELEMENTS DECIDE A BATTLE, the level does not: it makes breeding work (see HYBREEDING)
const ELEMENT_HP := [1.0, 1.95, 3.1, 4.5]       # health with 1, 2, 3, 4 elements
const ELEMENT_ATK := [1.0, 1.58, 2.15, 2.7]     # attack
const STRENGTH_MULT := [1.0, 1.15, 1.3, 1.45]   # how strong each of its strengths is
const TIER_LEVELS := [1, 4, 7]          # a creature grows at these levels (only how big it is)

# ---------------------------------------------------------------- HYBREEDING (on your ship)
# (Dec 25) THE REAL GAME takes days: an egg needs hours, the more elements the child has the longer -
# and because a child with new elements takes much longer than a copy of a parent, the clock tells
# you whether it worked. Players from before (the developer's accounts, `dev`) keep the test
# settings: every hour is 1.25 s and nothing takes more than 10 s.
const EGG_HOURS := {"pebble": 0.5, "glacia": 0.75, "mycelia": 1.0, "aquora": 1.5, "verdis": 2.0, "ferrum": 2.5,
	"voltara": 3.0, "solara": 3.5, "sun": 4.0}      # what each element adds (see egg_hours)
const FUSE_MINUTES := [8.0, 15.0, 25.0, 40.0, 60.0, 90.0, 120.0, 150.0]   # one fusion, per planet
const FIRST_FUSE_SECONDS := 40.0           # your very first fusion
const HURRY_MINUTES := 10.0                # one shard (x HURRY_GROWTH per freed planet) saves this much time
const HURRY_GROWTH := 1.5
# Hybreeding can fail: then a copy of one parent hatches. Higher levels = better chance. That is what
# levels are for: they do not change how a creature fights.
const HYBRID_CHANCE_BASE := 0.30          # two level-1 parents
const HYBRID_CHANCE_PER_LEVEL := 0.07     # + for every level above 1 (both parents counted)
const HYBRID_CHANCE_MAX := 0.95
const SELL_ENERGY := 1                    # selling a creature gives this much hybreeding energy

# ---------------------------------------------------------------- BATTLE (several combats per planet)
# the places where the creatures of both teams begin (ArenaSim.place): 8 beside each other, 4 rows each
const BOARD_COLS := 8
const BOARD_ROWS := 8           # rows 4 .. 7 are yours (below), 0 .. 3 those of the Umbra (above)
const START_COINS := 2
# ---- the planet economy (Emil, Nov 25 2026): occupied planets give animal samples, samples
# become one-element fighting creatures, shards level them, mines on freed planets make shards
## Shards (Dec 25, worked out with tools/economy.py: about three to four weeks to the Sun with two
## visits a day): 60 to begin with = two fusions, the first mine and a first level or two
const START_SHARDS := 60
const SAMPLES_PER_CREATURE := 3     # animals of a planet genmodded into one creature of its element
const CARGO_MAX := 12               # animals the capsule's hold takes (one bio-orb each)
const LAB_VERSION := 2              # save format of the genmod lab (only boarded animals)
const TRANSFORM_PRICE := 10         # shards for turning the samples into a creature
const MINE_RATE_BASE := 1.0         # (dev) shards per minute of the mine on the first planet ...
const MINE_RATE_GROWTH := 2.0       # ... and about twice as much on every next planet
const MINE_CAP_MINUTES := 30.0      # a mine holds this many minutes of production, then stops until collected
const HAZARD_EVERY_MIN := 15.0      # while you are away, the planet's danger comes about this often
const REAL_MINE_PER_HOUR := 1.0     # the real game: shards per HOUR on the first planet ...
const REAL_MINE_GROWTH := 1.7       # ... times this on every next planet
const REAL_MINE_HOURS := 10.0       # it fills up in ten hours: worth a visit in the morning and evening
const REAL_HAZARD_HOURS := 8.0      # the planet's danger comes about three times a day
const MINE_KIT_BASE := 20           # mine equipment price (shards) on the first planet, x2 per planet
const LEGEND_BONUS := 0.2           # a legend creature (field guide recipe): +20% health and attack
const GUIDE_UNLOCK := 0.5           # share of a planet's animals to discover for its legend recipe
const BREED_MIN_LEVEL := 4          # both parents must be at least this level to breed
const FREE_REWARD := 15             # shards for freeing planet n: 15 x 2^n
## THE UMBRA ARE AS STRONG AS THE BEST TEAM YOU CAN HAVE WHEN YOU COME TO THEM (planets 1 .. 8): so many
## elements each one wears, and a factor on health and attack (measured with tools/arena_test.gd: a well
## steered team with the right creatures frees the planet in about seven of ten tries). Whoever has not bred that far has next to no chance.
const UMBRA_ELS := [1, 1, 2, 2, 3, 3, 4, 4, 4]
const UMBRA_COUNT := [2, 3, 4, 5]   # of them in combat 1, 2, 3, 4
var umbra_boost: Array = [0.6, 0.80, 0.42, 1.35, 0.82, 0.63, 0.42, 0.37, 0.44]
const UMBRA_WAVE := [0.90, 0.96, 1.0, 1.04]
const LEVEL_PRICE_BASE := 6         # shards to level a creature: 6, 12, 24 ... (doubles per level)
const FEEDS_PER_LEVEL := 4          # a level takes this many feedings (each costs a part of the price)
const START_PLACES := 2
const MAX_PLACES := 5            # so many creatures of a side fight at once
const WIN_ROUNDS := 4           # combats to win to free the planet
const LIVES := 3                # combats you may lose
const SHOP_SIZE := 5
const BENCH_SIZE := 6
const PREP_TIME := 30.0
const LOSS_REWARD := 1
const ROTATE_PRICE := 1         # battle coins for five other creatures in the shop

const NAMES := ["Rocky", "Zib", "Nova", "Kip", "Vex", "Luma", "Orin", "Tess", "Bix", "Mira", "Juno", "Pax",
	"Quill", "Rex", "Sola", "Tiko", "Umi", "Vega", "Wren", "Yara", "Zed", "Ari", "Bo", "Cyra", "Dax", "Eli", "Fen"]

# ---------------------------------------------------------------- CURRENCIES (kept between battles)
# Rewards after a battle (coins). Gems: how to earn them comes later.
const REWARD_WIN_BASE := 30        # freeing a planet: 30 + 15 per planet step
const REWARD_WIN_PER_PLANET := 15
const REWARD_PER_COMBAT := 5       # +5 for every combat you won in that battle (also when you lose)
const REWARD_DEFEAT_BASE := 5      # consolation for a lost battle

const SAVE_PATH := "user://sunward_save.json"     # (the save of the first player, kept from before accounts)
const PROFILES_PATH := "user://players.json"

# ---------------------------------------------------------------- PLAYERS (accounts)
## Several people can play on this computer, each with their own saved game. No passwords.
## players.json: {"current": id, "users": [{"id", "name", "file", "created", "last"}]}
var users: Array = []
var user_id := ""
var save_path := SAVE_PATH
signal user_switched

# ---------------------------------------------------------------- STATE
var units: Array = []           # your crew (Dictionaries, see make_unit)
var conquered := 0              # highest freed planet (0 = only the asteroid)
var breed_charges := 0          # hybreeding energy: +1 per freed planet, +1 per sold creature
var breeding: Dictionary = {}   # {} or the creature in the lab: {"a", "b", "elements", "end" (unix time), "total", "chance"}
## (Dec 21) New creatures from the fusion lab come in a POD: they travel up with you and are
## cracked open on the ship (crack_pod) - only then do they join the army
var pods: Array = []
var new_unit_id := -1            # the creature last cracked out of its pod (the army shows it as NEW)
var genmod_job: Dictionary = {} # {} or the fusion in the tank: {"pid", "picks", "chance", "end", "total", "price", "v", "done", "ok", "unit"}
var next_id := 1
var coins := 0                  # currency kept between battles
var gems := 0                   # second currency (ways to earn them come later)
# Shards: mine currency, produced by the shard mines on freed planets. Players from before the
# shard rules (the developer's accounts) have infinitely many: spending them changes nothing and
# they show as "∞". New players start with START_SHARDS like everybody else.
## true = the test settings (short times, the Umbra always as strong as you are). All players from
## before Dec 25 have it; a new player plays the real game.
var dev := false
var orders := {}                # quests, daily orders, the ration card (see Orders)
var fuse_luck := 0.0            # every failed fusion makes the next one more likely
var first_fusion := true
const SHARD_RULES := 1              # saves from before this version: infinite shards
const INFINITE_SHARDS := 999999999
var infinite_shards := false
var _shards := 0
var shards: int:
	get:
		return INFINITE_SHARDS if infinite_shards else _shards
	set(v):
		if not infinite_shards:
			_shards = v
var samples := {}               # genmod lab on the ship: "planet_id" -> [animal species ids]
var sampled := {}               # "planet_id:species_id" -> true (species ever taken aboard)
var cargo: Array = []           # animals in the capsule's hold: [{pid, species}] (unloaded at the ship)
var mine_kits := {}             # mine equipment bought on the ship: "planet_id" -> number
## Development and exploration of freed planets, per planet id:
## {"buildings": {"<site index>": {"type": "gem_mine", "built_at": unix}},
##  "found": ["animal:snowpuff", "object:ice_core", ...], "pos": [capsule x, y, z, heading x, y, z (+ player on foot)],
##  "time": time of day (sun angle)}
## Building types are defined in PlanetDev (planet_dev.gd), landscapes in Biomes.
var planet_dev: Dictionary = {}
## The exploration capsule: hull 0..100, crashed = can't fly, repair_end = unix time when a running
## repair is done (0 = none). Repairs continue while the game is closed.
var capsule: Dictionary = {"hull": 100.0, "crashed": false, "repair_end": 0.0, "repair_total": 0.0}
var sun_freed := false             # the finale has been won
var online: Dictionary = {}        # the radio: call sign, friends, torches (see Radio)


func _ready() -> void:
	randomize()
	_load_users()
	load_game()


# ---------------------------------------------------------------- PLAYERS
func _load_users() -> void:
	users = []
	user_id = ""
	var data := SafeFile.read(PROFILES_PATH, func(d: Dictionary) -> bool: return typeof(d.get("users")) == TYPE_ARRAY and not (d["users"] as Array).is_empty())
	for u in data.get("users", []):
		if typeof(u) == TYPE_DICTIONARY and u.has("id") and u.has("file"):
			users.append({"id": str(u["id"]), "name": str(u.get("name", "Player")), "file": str(u["file"]),
				"created": float(u.get("created", now())), "last": float(u.get("last", 0.0))})
	user_id = str(data.get("current", ""))
	# (the list of the players is gone, but not their games)
	if users.is_empty() and FileAccess.file_exists(PROFILES_PATH):
		for n in DirAccess.get_files_at("user://"):
			if n.begins_with("save_p") and n.get_extension() == "json":
				users.append({"id": n.get_basename().substr(5), "name": "Player %s" % n.get_basename().substr(6), "file": "user://" + n, "created": now(), "last": 0.0})
	if users.is_empty():
		# first start with accounts: the existing saved game becomes the first player's
		users.append({"id": "p1", "name": "Player 1", "file": SAVE_PATH, "created": now(), "last": now()})
		user_id = "p1"
		_save_users()
	if user_by_id(user_id).is_empty():
		user_id = str(users[0]["id"])
	save_path = str(user_by_id(user_id)["file"])


func _save_users() -> void:
	SafeFile.write(PROFILES_PATH, JSON.stringify({"current": user_id, "users": users}, "\t"), true)


func user_by_id(id: String) -> Dictionary:
	for u: Dictionary in users:
		if str(u["id"]) == id:
			return u
	return {}


func current_user() -> Dictionary:
	return user_by_id(user_id)


## A short summary of a player's saved game (read from their save file, without loading it)
func user_summary(id: String) -> Dictionary:
	var u := user_by_id(id)
	if u.is_empty() or not FileAccess.file_exists(str(u["file"])):
		return {"freed": 0, "crew": 0, "coins": 0, "new": true, "done": false}
	return _summary(SafeFile.read(str(u["file"]), whole))


func _summary(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {"freed": 0, "crew": 0, "coins": 0, "new": true, "done": false}
	var crew_n := 0
	var crew = data.get("units", [])
	if typeof(crew) == TYPE_ARRAY:
		var crew_list: Array = crew
		crew_n = crew_list.size()
	return {"freed": int(data.get("conquered", 0)), "crew": crew_n,
		"coins": int(data.get("coins", 0)), "new": false, "done": bool(data.get("sun_freed", false)) or int(data.get("conquered", 0)) >= SUN}


## Saves the current player's game, then continues with another player's game
func switch_user(id: String) -> void:
	if user_by_id(id).is_empty():
		return
	if not user_id.is_empty() and id != user_id:
		save_game()
	user_id = id
	save_path = str(user_by_id(id)["file"])
	user_by_id(id)["last"] = now()
	_save_users()
	load_game()
	changed.emit()
	user_switched.emit()


## A new player with a new game (the name is cleaned up and made unique). Returns the id.
func create_user(player_name: String) -> String:
	var nm := player_name.strip_edges().substr(0, 20)
	if nm.is_empty():
		nm = "Player %d" % (users.size() + 1)
	var base := nm
	var k := 2
	while not user_named(nm).is_empty():
		nm = "%s %d" % [base, k]
		k += 1
	var n := 1
	while not user_by_id("p%d" % n).is_empty():
		n += 1
	var id := "p%d" % n
	users.append({"id": id, "name": nm, "file": "user://save_%s.json" % id, "created": now(), "last": now()})
	if not user_id.is_empty():
		save_game()
	user_id = id
	save_path = "user://save_%s.json" % id
	_save_users()
	new_game()
	save_game()
	changed.emit()
	user_switched.emit()
	return id


func user_named(player_name: String) -> Dictionary:
	for u: Dictionary in users:
		if str(u["name"]).to_lower() == player_name.to_lower():
			return u
	return {}


func rename_user(id: String, player_name: String) -> void:
	var u := user_by_id(id)
	var nm := player_name.strip_edges().substr(0, 20)
	if u.is_empty() or nm.is_empty():
		return
	var other := user_named(nm)
	if not other.is_empty() and str(other["id"]) != id:
		return
	u["name"] = nm
	_save_users()
	changed.emit()


## Removes a player and their saved game (not the one playing right now)
func delete_user(id: String) -> void:
	var u := user_by_id(id)
	if u.is_empty() or id == user_id:
		return
	SafeFile.erase(str(u["file"]))
	users.erase(u)
	_save_users()


func new_game() -> void:
	units = []
	conquered = 0
	breed_charges = 0
	breeding = {}
	next_id = 1
	coins = 0
	gems = 0
	infinite_shards = false
	dev = false
	orders = {}
	fuse_luck = 0.0
	first_fusion = true
	_shards = START_SHARDS
	samples = {}
	sampled = {}
	cargo = []
	genmod_job = {}
	pods = []
	mine_kits = {}
	planet_dev = {}
	sun_freed = false
	online = {}
	gear = {}
	trained = false
	capsule = {"hull": 100.0, "crashed": false, "repair_end": 0.0, "repair_total": 0.0}
	# (Dec 26: you yourself are no soldier any more - you fly, explore, catch and breed)
	units.append(make_unit(["pebble"], "Rocky"))
	units.append(make_unit(["pebble"], "Bix"))


## When the timer is over the egg is only READY - the player hatches it in the lab (hatch_now).
## This also catches timers that ran out while the game was closed (checked on the first frame).
func _process(_delta: float) -> void:
	if float(capsule["repair_end"]) > 0.0 and now() >= float(capsule["repair_end"]):
		capsule = {"hull": 100.0, "crashed": false, "repair_end": 0.0, "repair_total": 0.0}
		save_game()
		changed.emit()
		capsule_repaired.emit()
	if not breeding.is_empty() and not breeding.get("ready", false) and now() >= float(breeding["end"]):
		breeding["ready"] = true
		breeding["notified"] = false
		save_game()
		changed.emit()
		breeding_ready.emit()
	if not genmod_job.is_empty() and not bool(genmod_job.get("done", false)) and now() >= float(genmod_job["end"]):
		_finish_genmod()


static func now() -> float:
	return Time.get_unix_time_from_system()


# ---------------------------------------------------------------- HELPERS
func planet(n: int) -> Dictionary:
	return PLANETS[n]


func planet_index(id: String) -> int:
	for i in PLANETS.size():
		if PLANETS[i]["id"] == id:
			return i
	return 0


## Elements sorted from the outside to the sun, without doubles
func sort_elements(species: Array) -> Array:
	var out := []
	for p in PLANETS:
		if p["id"] in species:
			out.append(p["id"])
	return out


## A creature has exactly the strengths of its elements
func strengths_of(species: Array) -> Array:
	var out := []
	for s in sort_elements(species):
		out.append(PLANETS[planet_index(s)]["strength"])
	return out


func make_unit(species: Array, unit_name := "") -> Dictionary:
	var sp := sort_elements(species)
	var u := {
		"id": next_id,
		"name": unit_name if unit_name != "" else NAMES.pick_random(),
		"species": sp,
		"strengths": strengths_of(sp),
		"hybrid": sp.size() > 1,
		"lvl": 1,
	}
	next_id += 1
	return u


func get_unit(id: int) -> Variant:
	for u in units:
		if u["id"] == id:
			return u
	for u2 in pods:
		if u2["id"] == id:
			return u2
	return null


## Opens a creature's pod: it joins the army. Returns the creature ({} if there is none)
func crack_pod(id: int) -> Dictionary:
	for i in pods.size():
		if int(pods[i]["id"]) == id:
			var u: Dictionary = pods[i]
			pods.remove_at(i)
			units.append(u)
			new_unit_id = int(u["id"])
			Orders.event("pods", {})
			save_game()
			changed.emit()
			return u
	return {}


func species_name(u: Dictionary) -> String:
	var own := CreatureSpecies.label(u)
	if own != "":
		return own
	if u["species"].size() == 1:
		return PLANETS[planet_index(u["species"][0])]["species"]
	var parts := []
	for s in u["species"]:
		parts.append(PLANETS[planet_index(s)]["prefix"])
	return "-".join(parts) + " hybrid"


func unit_colors(u: Dictionary) -> Array:
	var cols := []
	for s in u["species"]:
		cols.append(PLANETS[planet_index(s)]["color"])
	return cols


func elements(u: Dictionary) -> int:
	return u["species"].size()


func level(u: Dictionary) -> int:
	return int(u.get("lvl", 1))


## Value of a strength in a creature with n elements (with caps, e.g. armor never reaches 100%)
func strength_value(id: String, n: int) -> float:
	var d: Dictionary = STRENGTHS[id]
	var v: float = float(d["v"]) * float(STRENGTH_MULT[clampi(n, 1, MAX_ELEMENTS) - 1])
	if STRENGTH_CAPS.has(d["fx"]):
		v = minf(v, STRENGTH_CAPS[d["fx"]])
	return v


## Battle stats: average of the elements, much more with every extra element. Its level does not count.
func unit_stats(u: Dictionary) -> Dictionary:
	var st := {"hp": 0.0, "atk": 0.0, "range": 0.0, "speed": 0.0, "cd": 0.0}
	for s in u["species"]:
		for k in st:
			st[k] += SPECIES_STATS[s][k]
	var n: float = u["species"].size()
	for k in st:
		st[k] /= n
	st["hp"] *= float(ELEMENT_HP[clampi(int(n), 1, MAX_ELEMENTS) - 1])
	st["atk"] *= float(ELEMENT_ATK[clampi(int(n), 1, MAX_ELEMENTS) - 1])
	var m := float(u.get("boost", 1.0))   # only the Umbra use this (to make fair waves)
	if u.get("legend", false):   # made from a planet's legend recipe (field guide)
		m *= 1.0 + LEGEND_BONUS
	st["hp"] *= m
	st["atk"] *= m
	# where its animals were caught (storm, night, deep sea ...)
	CatchTraits.apply_stats(u, st)
	return st


## Rough fighting value of a creature (used to make fair enemy waves)
func unit_value(u: Dictionary) -> float:
	var st := unit_stats(u)
	var v := sqrt(st["hp"] * st["atk"] / maxf(0.3, st["cd"]))
	v *= 1.0 + 0.05 * st["range"]
	v *= 1.0 + 0.1 * u["strengths"].size()
	return v


# ---------------------------------------------------------------- ROUNDS / SHOP
## Price in the shop: one coin for every element. The level costs nothing.
func unit_price(u: Dictionary) -> int:
	return maxi(1, elements(u))


## How much the coins of a battle are worth: as much as one of your five best creatures costs. So you can
## always pay two to begin with, and a seat and a creature more for every next combat.
func coin_scale() -> int:
	var pool: Array = units.map(func(u: Dictionary) -> int: return elements(u))
	pool.sort()
	pool.reverse()
	var sum := 0.0
	var n := mini(MAX_PLACES, pool.size())
	for i in n:
		sum += pool[i]
	return maxi(1, int(round(sum / maxf(1.0, n))))


## The coins you start a battle with (one is left for turning the shop over)
func start_coins() -> int:
	return START_COINS * coin_scale() + 1


## A new seat costs as many coins as you already have seats
func place_cost(places: int) -> int:
	return places * coin_scale()


## Coins after a won combat: 3, 4, 5 ... (grows with every win)
func win_reward(wins_before: int) -> int:
	return (3 + wins_before) * coin_scale() + 1


## A creature that only exists for one battle (Umbra, volunteers). Does not use up ids.
func temp_unit(species: Array, unit_name: String, lvl: int, id: int) -> Dictionary:
	var u := make_unit(species, unit_name)
	next_id -= 1
	u["id"] = id
	u["lvl"] = maxi(1, lvl)
	return u


## Volunteers (they only fight in this battle). They come from planets whose creatures you have made
## yourself: nobody fights for somebody who has never been to their world.
func mercenary(id: int) -> Dictionary:
	var known := {}
	for o: Dictionary in units:
		for e in o["species"]:
			if str(e) != "sun":
				known[str(e)] = true
	var u := temp_unit([known.keys().pick_random() if not known.is_empty() else "pebble"], NAMES.pick_random(), 1, id)
	u["merc"] = true
	return u


## THE VEILS. The Umbra of a planet wear veils; a veil lets almost nothing through until somebody tears
## it who carries the element it was made against - the worlds you come from. Which elements these are in
## the four combats (on the Sun: two in every combat, all eight together). So every planet counts.
func wave_veils(n: int, stage: int) -> Array:
	if n <= 1:
		return []
	var l: Array = [[n - 1], [n - 2], [maxi(0, n - 3)], [n - 1, n - 2]]
	if n == SUN:
		l = [[0, 1], [2, 3], [4, 5], [7, 6]]
	var out: Array = []
	for i: int in l[clampi(stage - 1, 0, 3)]:
		out.append(str(PLANETS[i]["id"]))
	return out


## Umbra wave for combat number `stage` (1, 2, 3, 4) on planet n: [unit, Vector2i cell] pairs. They wear
## what they have taken from the animals of the planet, and from those before it.
func enemy_wave(n: int, stage: int) -> Array:
	var st := clampi(stage - 1, 0, 3)
	var veils := wave_veils(n, stage)
	var out := []
	var count := int(UMBRA_COUNT[st])
	var els := int(UMBRA_ELS[n])
	for i in count:
		var sp: Array = [PLANETS[n]["id"]]
		for j in range(1, els):
			var k := posmod(n - 1 - (j - 1) - i % 2, maxi(1, n))
			while sp.has(PLANETS[k]["id"]) and sp.size() <= n:
				k = posmod(k - 1, maxi(1, n))
			sp.append(PLANETS[k]["id"])
		var boss := n == SUN and i == 0 and stage >= WIN_ROUNDS
		var title := "%s %s" % [ENEMY_NAME, ["Warden", "Raider", "Hunter", "Guard", "Reaver"][i % 5]]
		if boss:
			title = "Umbra Overlord"
		var u := temp_unit(sp, title, [1, 4, 7][clampi(els - 1, 0, 2)], -1000 - i)
		u["umbra"] = true
		u["boost"] = float(umbra_boost[n]) * float(UMBRA_WAVE[st])
		if not veils.is_empty():
			u["veil"] = veils[i % veils.size()]
			if boss and veils.size() > 1:
				u["veil2"] = veils[1]
		if boss:
			u["boss"] = true
			u["boost"] = float(u["boost"]) * 1.5
		var front := float(ArenaSim.ATTACK[str(PLANETS[n]["id"])]["range"]) < 7.7
		out.append([u, Vector2i([3, 6, 1, 4, 7][i], (3 if i % 2 == 0 else 2) if front else (2 if i % 2 == 0 else 1))])
	return out


## The training ground on Pebble: a few weak Umbra, as many as you bring
const TRAINING_SHARDS := 15
var trained := false                # (the shards for the first win there have been paid)


func training_wave(n: int) -> Array:
	var out: Array = []
	for i in clampi(n, 2, 4):
		var u := temp_unit([["pebble", "glacia", "verdis"][i % 3]], "%s Scout" % ENEMY_NAME, 1, -1000 - i)
		u["umbra"] = true
		u["boost"] = 0.62 + 0.10 * (coin_scale() - 1)
		out.append([u, Vector2i([3, 5, 2, 6][i], 3)])
	return out


## How quickly the bots of a planet think (never how strong they are)
func umbra_skill(n: int) -> float:
	return clampf(0.60 + 0.055 * n, 0.5, 1.0)


# ---------------------------------------------------------------- ARMOUR
## One piece from every planet (what it does: ArenaSim.GEAR). You learn to make it by carrying
## GEAR_KINDS different animals of the planet up to the ship, and make it for shards. planet -> the id of
## the creature that wears it, -1 = it hangs in the ship
const GEAR_KINDS := 3
var gear := {}


## Different animals of this planet you have had on board
func gear_kinds(planet_id: String) -> int:
	var n := 0
	for k: String in sampled:
		if k.begins_with(planet_id + ":"):
			n += 1
	return n


func gear_price(planet_id: String) -> int:
	return int(round(20.0 * pow(2.0, float(planet_index(planet_id)))))


## "" if this piece can be made now, otherwise why not
func can_make_gear(planet_id: String) -> String:
	if gear.has(planet_id):
		return "You have it already"
	var n := gear_kinds(planet_id)
	if n < GEAR_KINDS:
		return "Carry %d different animals of %s up to the ship (%d so far)" % [GEAR_KINDS, planet(planet_index(planet_id))["name"], n]
	if shards < gear_price(planet_id):
		return "Not enough shards (%d needed)" % gear_price(planet_id)
	return ""


func make_gear(planet_id: String) -> bool:
	if can_make_gear(planet_id) != "":
		return false
	shards -= gear_price(planet_id)
	gear[planet_id] = -1
	Orders.event("gear", {})
	changed.emit()
	save_game()
	return true


## The piece a creature wears ("" = none)
func gear_of(u: Dictionary) -> String:
	for k: String in gear:
		if int(gear[k]) == int(u.get("id", -5)) and int(gear[k]) >= 0:
			return k
	return ""


## Puts a piece on a creature (it takes off what it wore); id -1: back to the wall
func wear(planet_id: String, id: int) -> void:
	if not gear.has(planet_id):
		return
	for k: String in gear:
		if int(gear[k]) == id and id >= 0:
			gear[k] = -1
	gear[planet_id] = id
	changed.emit()
	save_game()


## Shards for freeing planet n
func free_reward(n: int) -> int:
	return FREE_REWARD * int(pow(2.0, float(n))) if dev else int(round(12.0 * pow(1.7, float(n))))


## Called after freeing planet n. No creatures come with it: its element is earned by landing
## there, catching its animals and genmodding them. You get shards and hybreeding energy.
## (Freeing a planet does NOT change any creature's level - see LEVELING below.)
func conquer(n: int) -> Array:
	conquered = n
	var joined := []
	if n < SUN:
		breed_charges += 1
		shards += free_reward(n)
	Orders.event("freed", {"n": n})
	changed.emit()
	save_game()
	return joined


# ---------------------------------------------------------------- LEVELING
## The only place where a creature's level changes. Nothing calls this yet: later, resources
## produced on freed planets (mines, food, other facilities) will be spent here to level creatures.
## Planet development -> resource production -> resource collection -> level_up(creature).
func level_up(u: Dictionary, amount := 1) -> void:
	set_level(u, level(u) + amount)


func set_level(u: Dictionary, lvl: int) -> void:
	u["lvl"] = maxi(1, lvl)
	u["feed"] = 0                   # feeding starts again for the next level
	Orders.event("level", {"lvl": int(u["lvl"])})
	Snd.ui("level_up", 0.8)
	leveled.emit(u)
	changed.emit()
	save_game()


# ---------------------------------------------------------------- HYBREEDING
## Chance of a new hybrid (otherwise a copy of a parent hatches)
func hybrid_chance(a: Dictionary, b: Dictionary) -> float:
	var extra := (level(a) - 1) + (level(b) - 1)
	return minf(HYBRID_CHANCE_MAX, HYBRID_CHANCE_BASE + HYBRID_CHANCE_PER_LEVEL * extra + Radio.bonus())


## Elements of the child: all elements of both parents
func child_elements(a: Dictionary, b: Dictionary) -> Array:
	return sort_elements(a["species"] + b["species"])


## Real seconds for a lab job of `hours` (dev: at most 10 s)
func lab_seconds(hours: float) -> float:
	if dev:
		return clampf(hours * 1.25, 2.0, 10.0)
	return hours * 3600.0


## Hours an egg with these elements needs. One element (a copy of a parent) 20 min .. 2 h 20,
## two 1 h 15 .. 6 h 30, three 9 .. 13 h, four 20 .. 25 h; the further in the planets, the longer.
static func egg_hours(els: Array) -> float:
	var sum := 0.0
	for e: String in els:
		sum += float(EGG_HOURS.get(e, 1.0))
	match els.size():
		0, 1:
			return sum * 0.67
		2:
			return sum
		3:
			return 7.7 + sum * 0.58
	return 17.8 + sum * 0.6


func breed_time(els: Array) -> float:
	return lab_seconds(egg_hours(els))


## Hours one fusion takes (they wait in the tank while you are away)
func genmod_hours(planet_id: String, _picks: Array) -> float:
	if not dev and first_fusion:
		return FIRST_FUSE_SECONDS / 3600.0
	return float(FUSE_MINUTES[clampi(planet_index(planet_id), 0, 7)]) / 60.0


func genmod_time(planet_id: String, picks: Array) -> float:
	if dev:
		return clampf(2.0 + planet_index(planet_id), 2.0, 10.0)
	return lab_seconds(genmod_hours(planet_id, picks))


## "4 h 30 min", "12 min", "40 s"
static func time_text(sec: float) -> String:
	var s := int(ceil(sec))
	if s >= 3600:
		var m := int(round((s % 3600) / 60.0))
		return "%d h" % (s / 3600) if m == 0 else ("%d h" % (s / 3600 + 1) if m == 60 else "%d h %02d min" % [s / 3600, m])
	if s >= 600:
		return "%d min" % int(ceil(s / 60.0))
	if s >= 60:
		return "%d min %02d s" % [s / 60, s % 60]
	return "%d s" % s


# ---------------------------------------------------------------- HURRY UP
## Shards for finishing now what still takes `left` seconds
func hurry_price(left: float) -> int:
	return maxi(1, int(ceil(left / 60.0 / HURRY_MINUTES * pow(HURRY_GROWTH, float(conquered)))))


func hurry_egg() -> bool:
	if breeding.is_empty() or is_ready_to_hatch() or shards < hurry_price(breeding_left()):
		return false
	shards -= hurry_price(breeding_left())
	breeding["end"] = now()
	save_game()
	changed.emit()
	return true


func hurry_fusion() -> bool:
	if not is_genmodding() or shards < hurry_price(genmod_left()):
		return false
	shards -= hurry_price(genmod_left())
	genmod_job["end"] = now()
	save_game()
	changed.emit()
	return true


func is_genmodding() -> bool:
	return not genmod_job.is_empty() and not bool(genmod_job.get("done", false))


## Starts a fusion (pays its shards): the three animals go into the fusion tank, the result
## (it worked or not) is known when the time is over. Returns "" or why not.
func start_genmod(planet_id: String, picks: Array) -> String:
	if not genmod_job.is_empty():
		return "The fusion tank is busy" if not bool(genmod_job.get("done", false)) else "Take the last result out first"
	var why := can_genmod(planet_id, picks)
	if why != "":
		return why
	var pool: Array = samples[planet_id]
	for sp: String in picks:
		pool.erase(sp)
	var price := genmod_price(planet_id)
	shards -= price
	var total := genmod_time(planet_id, picks)
	first_fusion = false
	Orders.event("fuse", {"pid": planet_id})
	Snd.ui("fuse_start", 0.9)
	genmod_job = {"pid": planet_id, "picks": picks.duplicate(), "chance": fuse_chance(picks, planet_id), "end": now() + total, "total": total, "price": price, "v": 2, "done": false,
		"legend": is_legend_recipe(planet_id, picks)}
	changed.emit()
	save_game()
	return ""


## Time left of the fusion (seconds)
func genmod_left() -> float:
	if genmod_job.is_empty():
		return 0.0
	return maxf(0.0, float(genmod_job["end"]) - now())


## When the time is over: did it work? Worked -> a new creature (the animals are used up);
## failed -> the animals are lost in the tank, but you choose a consolation: the shards back, or one
## of the three animals back into the lab (see settle_failed_genmod)
func _finish_genmod() -> void:
	var j := genmod_job
	var ok := randf() < float(j["chance"])
	j["done"] = true
	j["ok"] = ok
	var pid := str(j["pid"])
	if ok:
		var u := make_unit([pid])
		_from_animals(u, pid, j["picks"], bool(j.get("legend", false)))
		pods.append(u)                 # (in its pod - cracked open on the ship)
		j["unit"] = u["id"]
		fuse_luck = 0.0
	else:
		fuse_luck = minf(0.45, fuse_luck + 0.15)
	Snd.ui("shard" if ok else "fuse_fail", 0.9)
	Orders.event("fused", {"ok": ok, "pid": pid, "legend": bool(j.get("legend", false))})
	save_game()
	changed.emit()
	genmod_done.emit(ok)


## The lab shows the result once; then the tank is free again. A failed fusion is only cleared by
## choosing its consolation (settle_failed_genmod) - except old saves, where the animals came back.
func clear_genmod() -> void:
	if bool(genmod_job.get("done", false)) and not needs_consolation():
		genmod_job = {}
		save_game()
		changed.emit()


## A failed fusion waiting for you to choose: shards back or one animal back
func needs_consolation() -> bool:
	return bool(genmod_job.get("done", false)) and not bool(genmod_job.get("ok", false)) \
		and int(genmod_job.get("v", 1)) >= 2


## Shards you get back if you choose the shards after a failed fusion (what you paid)
func genmod_refund() -> int:
	return int(genmod_job.get("price", genmod_price(str(genmod_job.get("pid", "pebble")))))


## After a failed fusion: choice = "shards" -> the shards you paid come back; otherwise choice is
## the species id of one of the three animals -> it comes back into the lab. Empties the tank.
func settle_failed_genmod(choice: String) -> bool:
	if not needs_consolation():
		return false
	var pid := str(genmod_job["pid"])
	if choice == "shards":
		shards += genmod_refund()
	elif (genmod_job["picks"] as Array).has(choice):
		if not samples.has(pid):
			samples[pid] = []
		(samples[pid] as Array).append(choice)
	else:
		return false
	genmod_job = {}
	save_game()
	changed.emit()
	return true


func is_breeding() -> bool:
	return not breeding.is_empty()


## The single "breeding complete" state used by the notification and the lab button badge
func is_ready_to_hatch() -> bool:
	return not breeding.is_empty() and bool(breeding.get("ready", false))


## True until the player has seen/clicked the notification (saved, so it shows only once)
func needs_ready_notice() -> bool:
	return is_ready_to_hatch() and not bool(breeding.get("notified", false))


func acknowledge_ready() -> void:
	if is_ready_to_hatch() and not bool(breeding.get("notified", false)):
		breeding["notified"] = true
		save_game()


## The player hatches the egg in the lab (same chances as before: hybrid or a copy of a parent)
func hatch_now() -> void:
	if is_ready_to_hatch():
		_hatch()


func breeding_left() -> float:
	if breeding.is_empty():
		return 0.0
	return maxf(0.0, float(breeding["end"]) - now())


## "" if allowed, otherwise the reason
func can_breed(a, b) -> String:
	if not breeding.is_empty():
		return "The lab is busy - only one creature can grow at a time"
	if a == null or b == null or a["id"] == b["id"]:
		return "Pick two different creatures"
	if level(a) < BREED_MIN_LEVEL or level(b) < BREED_MIN_LEVEL:
		return "Both parents must be at least level %d - level them up with shards first" % BREED_MIN_LEVEL
	if breed_charges <= 0:
		return "No hybreeding energy left - free the next planet or sell a creature"
	var ch := child_elements(a, b)
	if ch.size() > MAX_ELEMENTS:
		return "Too many elements: the child would have %d, the maximum is %d" % [ch.size(), MAX_ELEMENTS]
	if ch.size() == a["species"].size() or ch.size() == b["species"].size():
		return "Nothing new: one parent already has every element of the other"
	return ""


## Starts hybreeding. Whether it worked is decided now - and the time tells it: a child with the
## elements of both takes hours longer than a copy of a parent. When the time is over the egg is
## ready and the player hatches it (hatch_now).
func breed(a: Dictionary, b: Dictionary) -> void:
	var chance := hybrid_chance(a, b)
	var worked := randf() < chance
	var copy: Dictionary = a if randf() < 0.5 else b
	var els: Array = child_elements(a, b) if worked else (copy["species"] as Array).duplicate()
	var total := breed_time(els)
	breeding = {"a": a["id"], "b": b["id"], "elements": child_elements(a, b).size(), "els": els, "worked": worked, "copy": copy["id"],
		"end": now() + total, "total": total, "chance": chance}
	breed_charges -= 1
	Snd.ui("fuse_start", 0.8, 1.15)
	Orders.event("breed", {})
	changed.emit()
	save_game()


func _hatch() -> void:
	var a = get_unit(int(breeding["a"]))
	var b = get_unit(int(breeding["b"]))
	var backup := breeding
	breeding = {}
	if a == null or b == null:
		changed.emit()
		save_game()
		return
	var chance: float = float(backup.get("chance", HYBRID_CHANCE_BASE))
	var worked: bool = bool(backup["worked"]) if backup.has("worked") else randf() < chance
	var child: Dictionary
	if worked:
		child = make_unit(child_elements(a, b))
		# the hybrid carries the animals of both parents (it shows traits of each)
		var dna: Array = AnimalTraits.genes_of(a).slice(0, 3)
		dna.append_array(AnimalTraits.genes_of(b).slice(0, 3))
		child["dna"] = dna
		# (Dec 24) what you can see of them: the body of one, the head of the other ...
		var pr := RandomNumberGenerator.new()
		pr.randomize()
		child["parts"] = CreatureSpecies.cross(CreatureSpecies.parts_of(a), CreatureSpecies.parts_of(b), pr)
		var tr := CatchTraits.merge(a.get("traits", []), b.get("traits", []))
		if not tr.is_empty():
			child["traits"] = tr
	else:
		var parent: Dictionary = (a if int(backup["copy"]) == int(a["id"]) else b) if backup.has("copy") else (a if randf() < 0.5 else b)
		child = make_unit(parent["species"])
		child["copy_of"] = parent["name"]
		child["dna"] = AnimalTraits.genes_of(parent).duplicate()
		child["parts"] = CreatureSpecies.parts_of(parent).duplicate()
		if parent.has("traits"):
			child["traits"] = (parent["traits"] as Array).duplicate()
	units.append(child)
	Orders.event("hatched", {"elements": elements(child), "worked": worked})
	changed.emit()
	save_game()
	hatched.emit(child)


## Selling a creature gives hybreeding energy. "" if it can be sold, otherwise why not.
func can_sell(u) -> String:
	if u == null:
		return "Pick a creature first."
	if not breeding.is_empty() and (int(breeding["a"]) == u["id"] or int(breeding["b"]) == u["id"]):
		return "This creature is in the lab right now."
	if units.size() <= 2:
		return "You need to keep at least 2 creatures."
	return ""


func sell_unit(u: Dictionary) -> void:
	if can_sell(u) != "":
		return
	units = units.filter(func(o): return o["id"] != u["id"])
	var worn := gear_of(u)
	if worn != "":
		gear[worn] = -1
	breed_charges += SELL_ENERGY
	Snd.ui("sell", 0.8)
	changed.emit()
	save_game()


# ---------------------------------------------------------------- REWARDS
## What a finished battle on planet n gives. `won` = planet freed, `combats_won` = rounds won.
func battle_reward(n: int, won: bool, combats_won: int) -> Dictionary:
	var c := REWARD_PER_COMBAT * combats_won
	if won:
		c += REWARD_WIN_BASE + REWARD_WIN_PER_PLANET * n
	else:
		c += REWARD_DEFEAT_BASE
	return {"coins": c, "gems": 0}


func add_reward(r: Dictionary) -> void:
	coins += int(r.get("coins", 0))
	gems += int(r.get("gems", 0))
	changed.emit()
	save_game()


# ---------------------------------------------------------------- PLANET DEVELOPMENT
## Only freed planets (not the Sun) can be developed.
func can_develop(n: int) -> bool:
	return n <= conquered and PlanetDev.has_world(planet(n)["id"])


## The saved state of one planet (created when needed)
func dev_state(planet_id: String) -> Dictionary:
	if not planet_dev.has(planet_id):
		planet_dev[planet_id] = {"buildings": {}, "found": [], "pos": []}
	var d: Dictionary = planet_dev[planet_id]
	if not d.has("found"):
		d["found"] = []
	if not d.has("pos"):
		d["pos"] = []
	return d


func is_found(planet_id: String, key: String) -> bool:
	return key in dev_state(planet_id)["found"]


## Remembers a discovered animal or object. Returns true if it is new.
func mark_found(planet_id: String, key: String) -> bool:
	if is_found(planet_id, key):
		return false
	(dev_state(planet_id)["found"] as Array).append(key)
	if key.begins_with("animal:"):
		Orders.event("scan", {"pid": planet_id, "id": key.substr(7)})
	changed.emit()
	save_game()
	return true


# ---------------------------------------------------------------- FIELD GUIDE
## Every animal species of a planet is a page of the field guide. Observing an animal (E) fills
## its page. Discover half of a planet's animals - including the three of its legend recipe - and
## the recipe works: those three animals always fuse, into a legend creature (+20% health and
## attack, its own name). Until then the guide shows which animals the recipe needs.
const LEGEND_NAMES := {"pebble": "Scrap Colossus", "glacia": "Frost Wyrm", "mycelia": "Spore Sovereign",
	"aquora": "Tide Leviathan", "verdis": "Thorn Monarch", "ferrum": "Forge Titan", "voltara": "Storm Herald",
	"solara": "Sun Seraph"}


func guide_species(planet_id: String) -> Array:
	var out: Array = []
	for e: Array in Biomes.planet_species(planet_id):
		var id := str(e[0])
		if not out.has(id):
			out.append(id)
	return out


func species_found(planet_id: String, species_id: String) -> bool:
	return is_found(planet_id, "animal:" + species_id)


## [discovered, all] species of a planet
func guide_progress(planet_id: String) -> Array:
	var all := guide_species(planet_id)
	var n := 0
	for id: String in all:
		if species_found(planet_id, id):
			n += 1
	return [n, all.size()]


## How many species of a planet you must discover for its legend recipe
func guide_needed(planet_id: String) -> int:
	return int(ceil(guide_species(planet_id).size() * GUIDE_UNLOCK))


## The legend recipe of a planet: its rarest hand-made animal and its two most common ones
func legend_recipe(planet_id: String) -> Array:
	var made: Array = []
	for e: Array in Biomes.planet_species(planet_id):
		# (Dec 25: only animals you can catch - rooted ones made two recipes impossible)
		if not str(e[0]).contains("_gen_") and Nature.temper(str(e[0]), Biomes.species(str(e[0]))) != "rooted":
			made.append(e)
	if made.size() < 3:
		made = Biomes.planet_species(planet_id).duplicate()
	var by_weight := made.duplicate()
	by_weight.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]) if int(a[1]) != int(b[1]) else str(a[0]) < str(b[0]))
	var out: Array = [str(by_weight[0][0])]
	for i in range(by_weight.size() - 1, -1, -1):
		var id := str(by_weight[i][0])
		if not out.has(id):
			out.append(id)
		if out.size() >= 3:
			break
	return out


func legend_unlocked(planet_id: String) -> bool:
	if not LEGEND_NAMES.has(planet_id):
		return false
	if int(guide_progress(planet_id)[0]) < guide_needed(planet_id):
		return false
	for id: String in legend_recipe(planet_id):
		if not species_found(planet_id, id):
			return false
	return true


## These lab entries are exactly the planet's (unlocked) legend recipe (in any order)
func is_legend_recipe(planet_id: String, picks: Array) -> bool:
	if picks.size() != SAMPLES_PER_CREATURE or not legend_unlocked(planet_id):
		return false
	var a := CatchTraits.species_list(picks)
	var b := legend_recipe(planet_id).duplicate()
	a.sort()
	b.sort()
	return a == b


func legend_name(planet_id: String) -> String:
	return str(LEGEND_NAMES.get(planet_id, "Legend"))



## Where the capsule was when leaving the planet: [x, y, z, heading x, y, z] ([] = new arrival),
## plus 6 more numbers (position and facing of the player) if the player was walking.
func explore_pos(planet_id: String) -> Array:
	return dev_state(planet_id)["pos"]


func set_explore_pos(planet_id: String, p: Vector3, heading: Vector3, on_foot := false, foot := Vector3.ZERO, foot_heading := Vector3.ZERO) -> void:
	var a: Array = [p.x, p.y, p.z, heading.x, heading.y, heading.z]
	if on_foot:
		a.append_array([foot.x, foot.y, foot.z, foot_heading.x, foot_heading.y, foot_heading.z])
	dev_state(planet_id)["pos"] = a
	save_game()


## Craters smashed by meteors: [x, y, z, radius, depth, height, seed] each
func save_craters(planet_id: String, list: Array) -> void:
	var flat: Array = []
	for c: Array in list:
		var d: Vector3 = c[0]
		flat.append_array([d.x, d.y, d.z, float(c[1]), float(c[2]), float(c[3]), float(c[4])])
	dev_state(planet_id)["craters"] = flat
	save_game()


func craters(planet_id: String) -> Array:
	var out: Array = []
	var flat: Array = planet_dev.get(planet_id, {}).get("craters", [])
	var i := 0
	while i + 6 < flat.size():
		out.append([Vector3(float(flat[i]), float(flat[i + 1]), float(flat[i + 2])).normalized(), float(flat[i + 3]),
			float(flat[i + 4]), float(flat[i + 5]), float(flat[i + 6])])
		i += 7
	return out


func buildings_on(planet_id: String) -> Dictionary:
	return planet_dev.get(planet_id, {}).get("buildings", {})


## The building on a site, or {} if the site is free.
func building_at(planet_id: String, site: int) -> Dictionary:
	return buildings_on(planet_id).get(str(site), {})


func building_price(type: String) -> Dictionary:
	return PlanetDev.BUILDINGS[type]["price"]


## "" if it can be built, otherwise why not.
func can_build(planet_id: String, site: int, type: String) -> String:
	if not PlanetDev.BUILDINGS.has(type):
		return "Unknown building"
	if site < 0 or site >= PlanetDev.SITE_COUNT:
		return "No building site"
	if not building_at(planet_id, site).is_empty():
		return "This site is already taken"
	var price := building_price(type)
	if int(price.get("kits", 0)) > int(mine_kits.get(planet_id, 0)):
		return "You need the mine equipment for this planet - buy it on your ship (%d shards)" % mine_kit_price(planet_index(planet_id))
	if gems < int(price.get("gems", 0)):
		return "Not enough gems (%d needed)" % int(price.get("gems", 0))
	if coins < int(price.get("coins", 0)):
		return "Not enough coins (%d needed)" % int(price.get("coins", 0))
	return ""


## Pays and places the building. Returns false if it is not possible.
func build(planet_id: String, site: int, type: String) -> bool:
	if can_build(planet_id, site, type) != "":
		return false
	var price := building_price(type)
	gems -= int(price.get("gems", 0))
	coins -= int(price.get("coins", 0))
	if int(price.get("kits", 0)) > 0:
		mine_kits[planet_id] = int(mine_kits.get(planet_id, 0)) - int(price["kits"])
	dev_state(planet_id)["buildings"][str(site)] = {"type": type, "built_at": now(), "collected": now(), "protect": 0, "damaged": false}
	changed.emit()
	save_game()
	return true


## An animal boarded into the capsule: it rides along as a sample until you fly up to the ship.
## Returns "" or why not (the hold is full).
func board_animal(planet_id: String, species_id: String, trait_id := "") -> String:
	if cargo.size() >= CARGO_MAX:
		return "The capsule's animal hold is full (%d) - fly up to the ship to unload." % CARGO_MAX
	cargo.append({"pid": planet_id, "species": species_id, "trait": trait_id})
	sampled[planet_id + ":" + species_id] = true
	changed.emit()
	save_game()
	return ""


## At the ship: the animals in the capsule go into the genmod lab's sample store.
## Returns how many were unloaded.
## (Dec 24) knocked out on a planet: an animal you were carrying is free again
func lose_cargo(planet_id: String, species_id: String) -> void:
	for i in range(cargo.size() - 1, -1, -1):
		if str(cargo[i]["pid"]) == planet_id and str(cargo[i]["species"]) == species_id:
			cargo.remove_at(i)
			changed.emit()
			return


func unload_cargo() -> int:
	var n := cargo.size()
	for c: Dictionary in cargo:
		var pid := str(c["pid"])
		if not samples.has(pid):
			samples[pid] = []
		(samples[pid] as Array).append(CatchTraits.sample(str(c["species"]), str(c.get("trait", ""))))
	cargo.clear()
	if n > 0:
		changed.emit()
		save_game()
	return n


## Animals of a planet waiting in the lab (species ids)
func samples_of(planet_id: String) -> Array:
	return samples.get(planet_id, [])


func sample_count(planet_id: String) -> int:
	return samples_of(planet_id).size()


## "" if these three animals of the planet can be genmodded into a creature, otherwise why not
func can_genmod(planet_id: String, picks: Array) -> String:
	if picks.size() != SAMPLES_PER_CREATURE:
		return "Choose %d animals of %s" % [SAMPLES_PER_CREATURE, planet(planet_index(planet_id))["name"]]
	var pool := samples_of(planet_id).duplicate()
	for s: String in picks:
		if not pool.has(s):
			return "That animal is not in the lab"
		pool.erase(s)
	if shards < genmod_price(planet_id):
		return "Not enough shards (%d needed)" % genmod_price(planet_id)
	return ""


## Shards for one fusion attempt: 10 on Pebble, twice as much on each planet further in
func genmod_price(planet_id: String) -> int:
	return int(TRANSFORM_PRICE * pow(2.0, float(planet_index(planet_id))))


## Chance that a fusion of these animals works: the mean of how well each species fuses (some
## species take to it much better than others, see AnimalTraits.fusibility)
func fuse_chance(picks: Array, planet_id := "") -> float:
	if picks.is_empty():
		return 0.0
	# the planet's legend recipe (field guide) always works once it is unlocked
	if planet_id != "" and is_legend_recipe(planet_id, picks):
		return 1.0
	var sum := 0.0
	for s: String in picks:
		sum += AnimalTraits.fusibility(CatchTraits.species_of(s))
	return clampf(sum / picks.size() + fuse_luck + Radio.bonus(), 0.1, 0.97)


## A creature genmodded from these animals (lab entries): its body (dna = the species), the
## traits from where they were caught, and - for the legend recipe - its legend name and bonus
func _from_animals(u: Dictionary, planet_id: String, picks: Array, legend: bool) -> void:
	u["dna"] = CatchTraits.species_list(picks)
	var tr := CatchTraits.from_samples(picks)
	if not tr.is_empty():
		u["traits"] = tr
	if legend:
		u["legend"] = true
		u["name"] = legend_name(planet_id)


## One fusion attempt (pays its shards): {"ok": true, "unit": creature} - the animals are used
## up - or {"ok": false} - the animals are still in the lab: try again, or bring them back.
## {} if it can't be tried at all.
func attempt_genmod(planet_id: String, picks: Array) -> Dictionary:
	if can_genmod(planet_id, picks) != "":
		return {}
	var price := genmod_price(planet_id)
	if randf() >= fuse_chance(picks, planet_id):
		shards -= price
		changed.emit()
		save_game()
		return {"ok": false}
	shards += TRANSFORM_PRICE - price          # (genmod below takes the base price)
	var u := genmod(planet_id, picks)
	return {"ok": true, "unit": u}


## (Dec 21) What these animals WOULD become (for the lab's preview): the creature, not added
## anywhere (the id counter is put back)
func preview_unit(planet_id: String, picks: Array) -> Dictionary:
	var keep := next_id
	var u := make_unit([planet_id], "?")
	next_id = keep
	_from_animals(u, planet_id, picks, is_legend_recipe(planet_id, picks))
	return u


## Animals of a planet in the capsule's hold (not yet in the lab)
func cargo_of(planet_id: String) -> int:
	var n := 0
	for c: Dictionary in cargo:
		if str(c["pid"]) == planet_id:
			n += 1
	return n


## (Dec 21) THE NEXT STEP - one short line, always what to do now (shown on the planet and on
## the galaxy map). `here`: the planet you are on ("" on the map)
func next_step(here := "") -> String:
	if is_genmodding():
		return "Your creature is growing in the fusion tank - %s left" % time_text(genmod_left())
	if bool(genmod_job.get("done", false)):
		return "Your fusion is ready - open the lab to meet your creature" + (" (0 at the capsule)" if here != "" else "")
	if not pods.is_empty():
		if here != "":
			return "Your new creature waits in its pod in the capsule - fly up to the ship (E at the capsule) and crack it open"
		return "A new creature waits in its pod - click the glowing pod to crack it open!"
	for n in range(0, mini(conquered, SUN - 1) + 1):
		var pid := str(planet(n)["id"])
		if sample_count(pid) + cargo_of(pid) >= SAMPLES_PER_CREATURE:
			var nm := str(planet(n)["name"])
			if here == pid:
				return "You have %d %s animals: fuse them into a fighting creature - 0 at the capsule" % [sample_count(pid) + cargo_of(pid), nm]
			if here == "":
				return "Fuse your %s animals into a creature: Lab (top bar)" % nm
	if here != "" and can_explore(planet_index(here)):
		var have := sample_count(here) + cargo_of(here)
		return "Catch animals for a creature: %d / %d - look at one and throw an orb (click or 1)" % [have, SAMPLES_PER_CREATURE]
	if units.size() < 3:
		var land := str(planet(mini(conquered, SUN - 1))["name"])
		return "Land on %s (click it, then Land) and catch %d animals for a new creature" % [land, SAMPLES_PER_CREATURE]
	if conquered + 1 < SUN:
		return "Free %s: click it on the map and start the battle" % str(planet(conquered + 1)["name"])
	return "Free the Sun: the last battle waits"


## Brings animals from the lab back to their planet (they are released there)
func release_animals(planet_id: String, picks: Array) -> void:
	var pool: Array = samples.get(planet_id, [])
	for s: String in picks:
		pool.erase(s)
	changed.emit()
	save_game()


## Genmod: three animals of a planet become one fighting creature of the planet's element. Its
## body is made of their traits (see AnimalTraits / CreatureForge grafts).
func genmod(planet_id: String, picks: Array) -> Dictionary:
	if picks.size() != SAMPLES_PER_CREATURE or shards < TRANSFORM_PRICE:
		return {}
	var pool: Array = samples[planet_id]
	for s: String in picks:
		pool.erase(s)
	shards -= TRANSFORM_PRICE
	var u := make_unit([planet_id])
	_from_animals(u, planet_id, picks, is_legend_recipe(planet_id, picks))
	units.append(u)
	changed.emit()
	save_game()
	return u


## (old name, kept for the autotest) genmods the first three animals of a planet
func can_transform(planet_id: String) -> String:
	var pool := samples_of(planet_id)
	if pool.size() < SAMPLES_PER_CREATURE:
		return "%d of %d animals of %s in the lab" % [pool.size(), SAMPLES_PER_CREATURE, planet(planet_index(planet_id))["name"]]
	return can_genmod(planet_id, pool.slice(0, SAMPLES_PER_CREATURE))


func transform_samples(planet_id: String) -> Dictionary:
	var pool := samples_of(planet_id)
	if pool.size() < SAMPLES_PER_CREATURE:
		return {}
	return genmod(planet_id, pool.slice(0, SAMPLES_PER_CREATURE))


func level_price(u: Dictionary) -> int:
	return LEVEL_PRICE_BASE * int(pow(2.0, float(level(u) - 1)))


func can_level(u: Dictionary) -> String:
	if level(u) >= 10:
		return "Highest level reached"
	if shards < level_price(u):
		return "Not enough shards (%d needed)" % level_price(u)
	return ""


## FEEDING: a creature levels up after FEEDS_PER_LEVEL feedings. Each feeding costs a quarter of
## the level price (rounded up); the feedings done so far are kept (also in the save).
func feeds(u: Dictionary) -> int:
	return int(u.get("feed", 0))


func feed_price(u: Dictionary) -> int:
	return maxi(1, ceili(level_price(u) / float(FEEDS_PER_LEVEL)))


func can_feed(u: Dictionary) -> String:
	if level(u) >= 10:
		return "Highest level reached"
	if shards < feed_price(u):
		return "Not enough shards (%d needed)" % feed_price(u)
	return ""


## Feeds a creature once (pays its shards). The last feeding of a level levels it up.
## Returns true if it was fed.
func feed(u: Dictionary) -> bool:
	if can_feed(u) != "":
		Snd.ui("error", 0.6)
		return false
	Snd.ui("feed", 0.8)
	shards -= feed_price(u)
	u["feed"] = feeds(u) + 1
	Orders.event("feed", {})
	if feeds(u) >= FEEDS_PER_LEVEL:
		level_up(u)                 # (resets the feedings, saves)
	else:
		changed.emit()
		save_game()
	return true


func buy_level(u: Dictionary) -> bool:
	if can_level(u) != "":
		return false
	shards -= level_price(u)
	level_up(u)
	return true


## Shards per minute of a mine on planet n (about twice as much as on the planet before)
func mine_rate(n: int) -> float:
	if not dev:
		return REAL_MINE_PER_HOUR / 60.0 * pow(REAL_MINE_GROWTH, float(n))
	return MINE_RATE_BASE * pow(MINE_RATE_GROWTH, float(n))


## "1.2 shards per hour" / "2 shards per minute"
func mine_rate_text(n: int) -> String:
	if dev:
		return "%d shards per minute" % int(mine_rate(n))
	var h := mine_rate(n) * 60.0
	return ("%.1f shards per hour" if h < 10.0 else "%.0f shards per hour") % h


func mine_minutes() -> float:
	return MINE_CAP_MINUTES if dev else REAL_MINE_HOURS * 60.0


func hazard_minutes() -> float:
	return HAZARD_EVERY_MIN if dev else REAL_HAZARD_HOURS * 60.0


func mine_kit_price(n: int) -> int:
	return int(MINE_KIT_BASE * pow(2.0, float(n)))


func can_buy_kit(n: int) -> String:
	if not can_develop(n):
		return "Free this planet first"
	if shards < mine_kit_price(n):
		return "Not enough shards (%d needed)" % mine_kit_price(n)
	return ""


## Shards as shown on the screen ("∞" for players with infinite shards)
func shards_text() -> String:
	return "∞" if infinite_shards else str(_shards)


## Sends unused mine equipment of planet n back to the ship's store: the shards come back
func return_kit(n: int) -> bool:
	var pid: String = planet(n)["id"]
	if int(mine_kits.get(pid, 0)) <= 0 or not mine_of(pid).is_empty():
		return false
	mine_kits[pid] = int(mine_kits.get(pid, 0)) - 1
	shards += mine_kit_price(n)
	changed.emit()
	save_game()
	return true


func buy_kit(n: int) -> bool:
	if can_buy_kit(n) != "":
		return false
	shards -= mine_kit_price(n)
	var pid: String = planet(n)["id"]
	mine_kits[pid] = int(mine_kits.get(pid, 0)) + 1
	changed.emit()
	save_game()
	return true


## The shard mine of a planet: [site, building] or [] if none
func mine_of(planet_id: String) -> Array:
	var bl := buildings_on(planet_id)
	for site in bl:
		if str(bl[site].get("type", "")) == "shard_mine":
			return [str(site), bl[site]]
	return []


## How many shards a mine holds: MINE_CAP_MINUTES of its production. When it is full it stops
## until you collect.
func mine_cap(n: int) -> int:
	return int(round(mine_rate(n) * mine_minutes()))


## Shards waiting in a mine (it works while you are away too, until it is full)
func mine_stock(planet_id: String) -> int:
	var m := mine_of(planet_id)
	if m.is_empty() or bool(m[1].get("damaged", false)):
		return 0
	var n := planet_index(planet_id)
	var mins := maxf(0.0, (now() - float(m[1].get("collected", now()))) / 60.0)
	return mini(int(mins * mine_rate(n)), mine_cap(n))


func collect_mine(planet_id: String) -> int:
	var m := mine_of(planet_id)
	if m.is_empty():
		return 0
	var got := mine_stock(planet_id)
	if got <= 0:
		return 0
	shards += got
	Orders.event("mine", {"got": got, "pid": planet_id})
	m[1]["collected"] = now()
	changed.emit()
	save_game()
	return got


## How likely one strike of the planet's danger wrecks the mine. It depends only on WHERE the
## mine stands (its "safety" 0..1, measured by the planet when it was built) - the player finds
## the good places by experience: 70 % on the worst ground, 0 % on the best.
func mine_hit_chance(planet_id: String) -> float:
	var m := mine_of(planet_id)
	if m.is_empty():
		return 0.0
	var safe := clampf(float(m[1].get("safety", 0.0)), 0.0, 1.0)
	return 0.7 * pow(1.0 - safe, 1.5)


## The planet's danger struck: true if it wrecked the mine (it stops, its shards are lost)
func hazard_hits_mine(planet_id: String) -> bool:
	var m := mine_of(planet_id)
	if m.is_empty() or bool(m[1].get("damaged", false)):
		return false
	m[1]["checked"] = now()
	if randf() >= mine_hit_chance(planet_id):
		m[1]["held"] = int(m[1].get("held", 0)) + 1
		save_game()
		return false
	m[1]["damaged"] = true
	m[1]["hit_at"] = now()
	m[1]["collected"] = now()
	changed.emit()
	save_game()
	return true


## While you were away the planet's danger came every HAZARD_EVERY_MIN minutes: roll for each
## time. Returns [strikes, wrecked?]
func hazard_catch_up(planet_id: String) -> Array:
	var m := mine_of(planet_id)
	if m.is_empty():
		return [0, false]
	var b: Dictionary = m[1]
	var since := now() - float(b.get("checked", b.get("built_at", now())))
	var strikes := int(since / (hazard_minutes() * 60.0))
	if strikes <= 0:
		return [0, false]
	b["checked"] = float(b.get("checked", now())) + strikes * hazard_minutes() * 60.0
	var wrecked := false
	for i in mini(strikes, 20):
		if bool(b.get("damaged", false)):
			break
		if randf() < mine_hit_chance(planet_id):
			# it worked until the strike: the shards made before are lost with it
			b["damaged"] = true
			b["hit_at"] = now()
			b["collected"] = now()
			wrecked = true
		else:
			b["held"] = int(b.get("held", 0)) + 1
	changed.emit()
	save_game()
	return [strikes, wrecked]


## Places the shard mine at a point on the planet (uses the mine equipment). safety: how well the
## spot shields it from the planet's danger (from SphereWorld.mine_safety)
func build_mine_at(planet_id: String, pos: Vector3, safety: float) -> String:
	if not mine_of(planet_id).is_empty():
		return "This planet already has its shard mine"
	if int(mine_kits.get(planet_id, 0)) <= 0:
		return "You need the mine equipment - buy it on your ship (%d shards)" % mine_kit_price(planet_index(planet_id))
	mine_kits[planet_id] = int(mine_kits.get(planet_id, 0)) - 1
	dev_state(planet_id)["buildings"]["0"] = {"type": "shard_mine", "built_at": now(), "collected": now(), "checked": now(),
		"damaged": false, "pos": [pos.x, pos.y, pos.z], "safety": safety, "held": 0}
	Orders.event("built", {"pid": planet_id})
	changed.emit()
	save_game()
	return ""


## Takes the mine apart: its shards are collected, the equipment goes back on board (to set it
## up somewhere else). A wrecked mine gives the equipment back too.
func dismantle_mine(planet_id: String) -> int:
	var m := mine_of(planet_id)
	if m.is_empty():
		return 0
	var got := collect_mine(planet_id)
	buildings_on(planet_id).erase(str(m[0]))
	mine_kits[planet_id] = int(mine_kits.get(planet_id, 0)) + 1
	changed.emit()
	save_game()
	return got


func mine_pos(planet_id: String) -> Vector3:
	var m := mine_of(planet_id)
	if m.is_empty() or not m[1].has("pos"):
		return Vector3.ZERO
	var a: Array = m[1]["pos"]
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func repair_price(planet_id: String) -> int:
	return int(mine_kit_price(planet_index(planet_id)) * 0.4)


func repair_mine(planet_id: String) -> String:
	var m := mine_of(planet_id)
	if m.is_empty() or not bool(m[1].get("damaged", false)):
		return "Nothing to repair"
	if shards < repair_price(planet_id):
		return "Not enough shards (%d needed)" % repair_price(planet_id)
	shards -= repair_price(planet_id)
	m[1]["damaged"] = false
	m[1]["collected"] = now()
	changed.emit()
	save_game()
	return ""


## Planets you can land on: the freed ones, and the next one still held by the Umbra (dark,
## dangerous - you go there to collect animal samples)
## Landing is only possible on freed planets: you first beat the Umbra there (who fight with
## that planet's element), then you land, catch its animals and genmod that element yourself
func can_explore(n: int) -> bool:
	return n >= 0 and n < SUN and PlanetDev.has_world(planet(n)["id"]) and n <= conquered


# ---------------------------------------------------------------- CAPSULE DAMAGE AND REPAIR
func capsule_damage(amount: float, crash: bool) -> void:
	capsule["hull"] = clampf(float(capsule["hull"]) - amount, 0.0, 100.0)
	if crash or float(capsule["hull"]) <= 0.0:
		capsule["crashed"] = true
		capsule["hull"] = 0.0
	save_game()
	changed.emit()


## Damaged too badly to fly (it crashed. Storms and floods do it no harm: Dec 26)
func capsule_needs_fix() -> bool:
	return bool(capsule["crashed"]) or float(capsule["hull"]) < 60.0


func capsule_repairing() -> bool:
	return float(capsule["repair_end"]) > 0.0


func capsule_repair_left() -> float:
	return maxf(0.0, float(capsule["repair_end"]) - now())


## [coins, seconds] for repairing the current damage (worse damage costs more).
## Repairs are instant for now (seconds = 0); a repair time can be added here later.
## Repairs are free for now: set REPAIR_COSTS to true to charge coins again.
const REPAIR_COSTS := false


func capsule_repair_price() -> Array:
	if not REPAIR_COSTS:
		return [0, 0.0]
	var dmg := 100.0 - float(capsule["hull"])
	if bool(capsule["crashed"]):
		return [12 + int(dmg * 0.25), 0.0]
	return [2 + int(dmg * 0.15), 0.0]


## Pays and repairs. "" if it worked, otherwise why not.
func start_capsule_repair() -> String:
	var cost := int(capsule_repair_price()[0])
	if coins < cost:
		return "Not enough coins: the repair costs %d, you have %d. Win battles to earn more." % [cost, coins]
	coins -= cost
	capsule = {"hull": 100.0, "crashed": false, "repair_end": 0.0, "repair_total": 0.0}
	save_game()
	changed.emit()
	capsule_repaired.emit()
	return ""


# ---------------------------------------------------------------- SAVE / LOAD
var autotest := false        # the automatic test run (AutoTest): never writes the save game


func save_game() -> void:
	if autotest:
		return
	if not SafeFile.write(save_path, JSON.stringify(_all()), true):
		save_failed.emit()


signal save_failed


func _all() -> Dictionary:
	return {"version": 2, "units": units, "conquered": conquered,
		"breed_charges": breed_charges, "next_id": next_id, "breeding": breeding, "coins": coins, "gems": gems,
		"shards": _shards, "infinite_shards": infinite_shards, "shard_rules": SHARD_RULES, "samples": samples, "lab_version": LAB_VERSION, "genmod_job": genmod_job, "sampled": sampled, "mine_kits": mine_kits, "cargo": cargo,
		"planet_dev": planet_dev, "capsule": capsule, "sun_freed": sun_freed, "pods": pods,
		"dev": dev, "orders": orders, "fuse_luck": fuse_luck, "first_fusion": first_fusion, "online": online, "gear": gear, "trained": trained}


## Is this a saved game one can go on with?
func whole(d: Dictionary) -> bool:
	return int(d.get("version", 0)) in [1, 2] and typeof(d.get("units")) == TYPE_ARRAY and not (d["units"] as Array).is_empty() and d.has("conquered")


## Earlier versions of the game being played: [{"path", "time", "freed", "crew", "coins"}], newest first
func earlier_games() -> Array:
	var out: Array = []
	for b: Dictionary in SafeFile.backups(save_path):
		var d := SafeFile._parse(str(b["path"]))
		if whole(d):
			var e := _summary(d)
			e.merge(b)
			out.append(e)
	return out


## Goes back to an earlier version (the present one is kept as a backup itself)
func go_back_to(path: String) -> void:
	save_game()
	SafeFile.keep(save_path, true)
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(save_path))
	load_game()
	changed.emit()
	user_switched.emit()


func load_game() -> void:
	new_game()
	var data := SafeFile.read(save_path, whole)
	if data.is_empty():
		return
	units = []
	for u in data["units"]:
		u["id"] = int(u["id"])
		u["lvl"] = int(u.get("lvl", 1))
		u.erase("power")
		u.erase("cell")
		var sp: Array = sort_elements(u["species"])
		u["species"] = sp.slice(0, MAX_ELEMENTS)
		u["strengths"] = strengths_of(u["species"])
		u["hybrid"] = u["species"].size() > 1
		if u.has("traits"):
			u["traits"] = CatchTraits.merge(u["traits"] if typeof(u["traits"]) == TYPE_ARRAY else [], [])
		units.append(u)
	# (Dec 26) the astronaut has left the army: a creature of the same level has taken the place
	for u2: Dictionary in units:
		if u2.get("hero", false):
			var taken := units.map(func(o: Dictionary) -> String: return str(o["name"]))
			for nm: String in NAMES:
				if not taken.has(nm):
					u2["name"] = nm
					break
		u2.erase("hero")
	conquered = int(data["conquered"])
	breed_charges = int(data["breed_charges"])
	next_id = int(data["next_id"])
	coins = int(data.get("coins", 0))
	gems = int(data.get("gems", 0))
	_shards = int(data.get("shards", START_SHARDS))
	# players that existed before the shard rules keep infinite shards; new ones never get them
	infinite_shards = bool(data.get("infinite_shards", not data.has("shard_rules")))
	# (Dec 25) everybody who played before keeps the test settings
	dev = bool(data.get("dev", true))
	var od = data.get("orders", {})
	orders = od if typeof(od) == TYPE_DICTIONARY else {}
	var ol = data.get("online", {})
	online = ol if typeof(ol) == TYPE_DICTIONARY else {}
	trained = bool(data.get("trained", false))
	gear = {}
	var ge = data.get("gear", {})
	if typeof(ge) == TYPE_DICTIONARY:
		for k in ge:
			if ArenaSim.GEAR.has(str(k)):
				gear[str(k)] = int(ge[k])
	fuse_luck = float(data.get("fuse_luck", 0.0))
	first_fusion = bool(data.get("first_fusion", false))
	sampled = {}
	var sd = data.get("sampled", {})
	if typeof(sd) == TYPE_DICTIONARY:
		for k in sd:
			sampled[str(k)] = true
	# the genmod lab holds only animals really carried up in the capsule. (Saves from before
	# lab version 2 still had samples taken by just holding / inspecting animals: dropped once.)
	samples = {}
	var sm = data.get("samples", {})
	if typeof(sm) == TYPE_DICTIONARY and int(data.get("lab_version", 0)) >= LAB_VERSION:
		for k in sm:
			var list: Array = []
			if typeof(sm[k]) == TYPE_ARRAY:
				for s2 in sm[k]:
					list.append(str(s2))
			samples[str(k)] = list
	genmod_job = {}
	var gj = data.get("genmod_job", {})
	if typeof(gj) == TYPE_DICTIONARY and gj.has("pid") and gj.has("picks") and gj.has("end"):
		genmod_job = gj
	cargo = []
	var cg = data.get("cargo", [])
	if typeof(cg) == TYPE_ARRAY:
		for c in cg:
			if typeof(c) == TYPE_DICTIONARY and c.has("pid") and c.has("species"):
				cargo.append({"pid": str(c["pid"]), "species": str(c["species"]), "trait": str(c.get("trait", ""))})
	mine_kits = {}
	var mk = data.get("mine_kits", {})
	if typeof(mk) == TYPE_DICTIONARY:
		for k in mk:
			mine_kits[str(k)] = int(mk[k])
	sun_freed = bool(data.get("sun_freed", false))
	pods = []
	var pdl = data.get("pods", [])
	if typeof(pdl) == TYPE_ARRAY:
		for pu in pdl:
			if typeof(pu) == TYPE_DICTIONARY:
				pods.append(pu)
	var cs = data.get("capsule", {})
	if typeof(cs) == TYPE_DICTIONARY:
		capsule = {"hull": clampf(float(cs.get("hull", 100.0)), 0.0, 100.0), "crashed": bool(cs.get("crashed", false)),
			"repair_end": float(cs.get("repair_end", 0.0)), "repair_total": float(cs.get("repair_total", 0.0))}
		if not capsule["crashed"]:           # (what a storm had done to it before)
			capsule["hull"] = 100.0
	var pd = data.get("planet_dev", {})
	if typeof(pd) == TYPE_DICTIONARY:
		for pid in pd:
			var st = pd[pid]
			if typeof(st) != TYPE_DICTIONARY:
				continue
			var blds = st.get("buildings", {})
			var clean := {}
			if typeof(blds) == TYPE_DICTIONARY:
				for site in blds:
					var b = blds[site]
					if typeof(b) == TYPE_DICTIONARY and PlanetDev.BUILDINGS.has(str(b.get("type", ""))) \
							and typeof(b.get("pos")) == TYPE_ARRAY and b["pos"].size() == 3:
						clean[str(site)] = {"type": str(b["type"]), "built_at": float(b.get("built_at", 0)),
							"collected": float(b.get("collected", b.get("built_at", 0))), "checked": float(b.get("checked", b.get("built_at", 0))),
							"damaged": bool(b.get("damaged", false)), "pos": [float(b["pos"][0]), float(b["pos"][1]), float(b["pos"][2])],
							"safety": float(b.get("safety", 0.0)), "held": int(b.get("held", 0)), "hit_at": float(b.get("hit_at", 0))}
			var found: Array = []
			if typeof(st.get("found", [])) == TYPE_ARRAY:
				for k in st["found"]:
					found.append(str(k))
			var pos: Array = []
			var sp = st.get("pos", [])
			if typeof(sp) == TYPE_ARRAY and (sp.size() == 6 or sp.size() == 12):
				for v in sp:
					pos.append(float(v))
			planet_dev[str(pid)] = {"buildings": clean, "found": found, "pos": pos}
			# (Dec 25: craters came from the capsule's cannon, which is gone - so are they)
			var cr = st.get("craters", []) if data.has("dev") else []
			if typeof(cr) == TYPE_ARRAY and cr.size() % 7 == 0:
				var cl: Array = []
				for v in cr:
					cl.append(float(v))
				planet_dev[str(pid)]["craters"] = cl
			if st.has("time"):
				planet_dev[str(pid)]["time"] = float(st["time"])
	var br = data.get("breeding", {})
	if typeof(br) == TYPE_DICTIONARY and not br.is_empty():
		breeding = {"a": int(br["a"]), "b": int(br["b"]), "elements": int(br.get("elements", 2)), "end": float(br["end"]),
			"total": float(br["total"]), "chance": float(br.get("chance", HYBRID_CHANCE_BASE)),
			"ready": bool(br.get("ready", false)), "notified": bool(br.get("notified", false))}
		if br.has("worked") and typeof(br.get("els")) == TYPE_ARRAY:
			breeding["els"] = br["els"]
			breeding["worked"] = bool(br["worked"])
			breeding["copy"] = int(br.get("copy", br["a"]))


func reset_game() -> void:
	var keep := online           # (a new start is still the same person: the friends stay)
	SafeFile.keep(save_path, true)
	new_game()
	online = keep
	save_game()
	changed.emit()
