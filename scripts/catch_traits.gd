class_name CatchTraits
extends RefCounted
## Where and when an animal is caught shapes the creature made from it. An animal caught in a
## storm, at night, deep in the sea, high on a mountain ... carries a small bonus ("Storm-born",
## "Night-caught" ...). You see it on the animal while you hold it - before you take it aboard -
## and the creature genmodded from it keeps it (a creature keeps up to 3 different ones; a
## hybrid inherits those of its parents).
##
## In the lab an animal is stored as "species" or "species@trait" (see Game.samples).

const MAX_PER_CREATURE := 3

## name, what it does (shown to the player), the effect: hp / atk (+x), range (+hexes), or a battle
## effect for BattleSim (fx: haste = faster attacks, dodge, armor)
const TRAITS := {
	"storm": {"name": "Storm-born", "desc": "+15% attack speed", "fx": {"haste": 0.15}, "color": Color("#b49cff")},
	"rain": {"name": "Rain-soaked", "desc": "+12% health", "hp": 0.12, "color": Color("#7fc8ff")},
	"snow": {"name": "Frost-hardened", "desc": "takes 8% less damage", "fx": {"armor": 0.08}, "color": Color("#d8f4ff")},
	"night": {"name": "Night-caught", "desc": "dodges 10% of attacks", "fx": {"dodge": 0.10}, "color": Color("#8a8cff")},
	"dusk": {"name": "Twilight", "desc": "+10% attack", "atk": 0.10, "color": Color("#ffb07a")},
	"deep": {"name": "Deep-sea", "desc": "+15% health", "hp": 0.15, "color": Color("#3fb0ff")},
	"peak": {"name": "Highlander", "desc": "+1 attack range", "range": 1.0, "color": Color("#c8e0a0")},
	"giant": {"name": "Giant-blood", "desc": "+8% health and attack", "hp": 0.08, "atk": 0.08, "color": Color("#ffd27a")},
}

## How high above the sea (metres) counts as a mountain
const PEAK_HEIGHT := 9.0


# ---------------------------------------------------------------- lab entries
static func species_of(sample: String) -> String:
	var i := sample.find("@")
	return sample if i < 0 else sample.substr(0, i)


static func trait_of(sample: String) -> String:
	var i := sample.find("@")
	return "" if i < 0 else sample.substr(i + 1)


static func sample(species: String, trait_id: String) -> String:
	return species if trait_id == "" else "%s@%s" % [species, trait_id]


static func species_list(samples: Array) -> Array:
	var out: Array = []
	for s in samples:
		out.append(species_of(str(s)))
	return out


static func name_of(trait_id: String) -> String:
	return str(TRAITS[trait_id]["name"]) if TRAITS.has(trait_id) else ""


## "Storm-born (+15% attack speed)"
static func label(trait_id: String) -> String:
	if not TRAITS.has(trait_id):
		return ""
	return "%s (%s)" % [TRAITS[trait_id]["name"], TRAITS[trait_id]["desc"]]


static func color(trait_id: String) -> Color:
	return TRAITS[trait_id]["color"] if TRAITS.has(trait_id) else Color.WHITE


## The traits a creature gets from the animals (lab entries) it was made of: each kind once
static func from_samples(samples: Array) -> Array:
	var out: Array = []
	for s in samples:
		var t := trait_of(str(s))
		if t != "" and not out.has(t) and out.size() < MAX_PER_CREATURE:
			out.append(t)
	return out


## A hybrid keeps the traits of both parents (each kind once, up to 3)
static func merge(a: Array, b: Array) -> Array:
	var out: Array = []
	for t in a + b:
		if TRAITS.has(str(t)) and not out.has(str(t)) and out.size() < MAX_PER_CREATURE:
			out.append(str(t))
	return out


# ---------------------------------------------------------------- effects
## hp / atk / range bonuses of a creature's traits (multiplied into its stats by Game.unit_stats)
static func apply_stats(u: Dictionary, st: Dictionary) -> void:
	for t in u.get("traits", []):
		var d: Dictionary = TRAITS.get(str(t), {})
		if d.has("hp"):
			st["hp"] *= 1.0 + float(d["hp"])
		if d.has("atk"):
			st["atk"] *= 1.0 + float(d["atk"])
		if d.has("range"):
			st["range"] += float(d["range"])


## battle effects (BattleSim fx) of a creature's traits, added to fx
static func apply_fx(u: Dictionary, fx: Dictionary) -> void:
	for t in u.get("traits", []):
		var d: Dictionary = TRAITS.get(str(t), {})
		var f: Dictionary = d.get("fx", {})
		for k in f:
			fx[k] = float(fx.get(k, 0.0)) + float(f[k])


# ---------------------------------------------------------------- on the planet
## The trait an animal gets if it is caught right now (or "" - an ordinary catch). The first
## matching condition wins: the weather, then the time of day, then where it is, then its size.
static func on_planet(world: Node, animal: Node, in_water: bool) -> String:
	var w = world.get("weather")
	if w != null:
		if float(w.get("lightning")) > 0.25 or (float(w.get("wind")) > 1.5 and float(w.get("rain")) > 0.3):
			return "storm"
		var am: Dictionary = w.get("amounts") if w.get("amounts") is Dictionary else {}
		if float(am.get("snow", 0.0)) > 0.45:
			return "snow"
		if float(w.get("rain")) > 0.4 or float(am.get("rain", 0.0)) > 0.4:
			return "rain"
	var day := float(world.get("daylight")) if world.get("daylight") != null else 1.0
	if day < 0.18:
		return "night"
	if day < 0.55:
		return "dusk"
	if in_water:
		return "deep"
	if animal is Node3D and world.has_method("floor_radius"):
		var p: Vector3 = (animal as Node3D).global_position
		var sea := float(world.get("radius"))
		if float(world.get("water_level")) > -900.0:
			sea = float(world.call("water_radius"))
		if p.length() - sea > PEAK_HEIGHT:
			return "peak"
	if animal != null and animal.get("size") != null and float(animal.get("size")) >= 0.9:
		return "giant"
	return ""
