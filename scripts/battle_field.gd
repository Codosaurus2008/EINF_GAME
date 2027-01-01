class_name BattleField
extends RefCounted
## Two things that make the placement on the board a real decision:
##
## TEAM BONUSES: 2 creatures of the same element on your board give that element's bonus to all
## of them, 4 give it twice as strong (a hybrid counts for each of its elements). Only your team
## gets them - the Umbra all fight with one stolen element.
##
## THE BATTLEFIELD: every combat is fought in the planet's weather and at a time of day (the
## forecast is shown while you prepare). Some elements are stronger in it, some weaker - for
## both sides (the Umbra of a planet fight with its element, so e.g. rain on Aquora makes them
## stronger too). The Umbra are a bit stronger at night. On the Sun the ground burns.

const TIER_AT := [2, 4]

## element -> name, what it does per tier, the effect per tier: fx (BattleSim) or hp / atk
const SYNERGIES := {
	"pebble": {"name": "Scrap crew", "desc": ["+10% health", "+20% health"], "hp": [0.10, 0.20]},
	"glacia": {"name": "Ice wall", "desc": ["take 10% less damage", "take 20% less damage"], "fx": "armor", "v": [0.10, 0.20]},
	"mycelia": {"name": "Spore cloud", "desc": ["hits poison (+25% damage over time)", "hits poison (+50% damage over time)"], "fx": "poison", "v": [0.25, 0.5]},
	"aquora": {"name": "Tide", "desc": ["heal 1% health a second", "heal 2% health a second"], "fx": "regen", "v": [0.01, 0.02]},
	"verdis": {"name": "Pack hunt", "desc": ["+10% attack", "+20% attack"], "atk": [0.10, 0.20]},
	"ferrum": {"name": "Forge line", "desc": ["ignore armor, +10% damage", "ignore armor, +20% damage"], "fx": "pierce", "v": [0.10, 0.20]},
	"voltara": {"name": "Overcharge", "desc": ["+12% attack speed", "+25% attack speed"], "fx": "haste", "v": [0.12, 0.25]},
	"solara": {"name": "Focus", "desc": ["8% chance of double damage", "16% chance of double damage"], "fx": "crit", "v": [0.08, 0.16]},
}

## the weather kinds of the battlefield and what they do: [element, effect, value]
## (effect: atk / hp = +x, or a BattleSim fx: haste, armor, dodge)
const WEATHER := {
	"clear": {"name": "Clear sky", "fx": [["solara", "atk", 0.12], ["pebble", "atk", 0.05]]},
	"storm": {"name": "Storm", "fx": [["voltara", "atk", 0.20], ["voltara", "haste", 0.10], ["aquora", "hp", 0.10], ["solara", "atk", -0.15]]},
	"rain": {"name": "Rain", "fx": [["aquora", "atk", 0.15], ["mycelia", "atk", 0.10], ["ferrum", "atk", -0.10], ["solara", "atk", -0.10]]},
	"snow": {"name": "Snow", "fx": [["glacia", "armor", 0.12], ["glacia", "hp", 0.10], ["verdis", "atk", -0.10]]},
	"heat": {"name": "Heat", "fx": [["ferrum", "atk", 0.15], ["solara", "atk", 0.10], ["glacia", "hp", -0.12]]},
	"dust": {"name": "Dust", "fx": [["pebble", "hp", 0.12], ["verdis", "dodge", 0.08], ["solara", "atk", -0.10]]},
	"fog": {"name": "Fog", "fx": [["verdis", "atk", 0.15], ["mycelia", "hp", 0.10], ["solara", "atk", -0.10]]},
	"solar": {"name": "Solar fire", "fx": [["solara", "atk", 0.10], ["ferrum", "hp", 0.10]], "burn": 0.006},
}
const TIMES := {
	"day": {"name": "Day", "fx": [["solara", "atk", 0.05]]},
	"dusk": {"name": "Dusk", "fx": [["verdis", "atk", 0.08]]},
	"night": {"name": "Night", "fx": [["solara", "atk", -0.15], ["mycelia", "atk", 0.10], ["umbra", "atk", 0.08]]},
}
const STAT_WORDS := {"atk": "attack", "hp": "health", "haste": "attack speed", "armor": "less damage taken", "dodge": "dodge"}


# ---------------------------------------------------------------- the forecast
## The planet's own weather kinds (Weather.KINDS), sorted into the battlefield kinds
static func category(k: Dictionary) -> String:
	var parts: Dictionary = k.get("particles", {})
	if float(k.get("lightning", 0.0)) >= 0.5 or (float(k.get("wind", 0.0)) >= 1.5 and parts.has("rain")):
		return "storm"
	if float(parts.get("snow", 0.0)) >= 0.5:
		return "snow"
	if float(parts.get("rain", 0.0)) >= 0.5 or float(k.get("rain", 0.0)) >= 0.5:
		return "rain"
	if parts.has("embers") or parts.has("ash") or float(k.get("haze", 0.0)) >= 1.0:
		return "heat"
	if float(parts.get("dust", 0.0)) >= 0.8:
		return "dust"
	if float(k.get("fog", 1.0)) >= 2.5:
		return "fog"
	return "clear"


## The conditions of one combat on planet n: {"weather", "wname" (the planet's word), "time"}
static func roll(n: int, rng: RandomNumberGenerator) -> Dictionary:
	var pid := str(Game.planet(n)["id"])
	if pid == "sun":
		return {"weather": "solar", "wname": "Solar fire", "time": "day"}
	var kinds: Array = Weather.KINDS.get(pid, [])
	var weather := "clear"
	var wname := "Clear sky"
	if not kinds.is_empty():
		var k: Dictionary = kinds[rng.randi() % kinds.size()]
		weather = category(k)
		wname = str(k.get("name", WEATHER[weather]["name"]))
	var r := rng.randf()
	var time := "day" if r < 0.5 else ("dusk" if r < 0.75 else "night")
	return {"weather": weather, "wname": wname, "time": time}


## Every effect of the conditions: [element (or "umbra"), effect, value]
static func effects(field: Dictionary) -> Array:
	var out: Array = []
	if field.is_empty():
		return out
	out.append_array(WEATHER.get(str(field.get("weather", "clear")), WEATHER["clear"])["fx"])
	out.append_array(TIMES.get(str(field.get("time", "day")), TIMES["day"])["fx"])
	return out


static func _el_name(e: String) -> String:
	if e == "umbra":
		return "Umbra"
	return str(Game.planet(Game.planet_index(e))["name"])


static func _effect_text(eff: String, v: float) -> String:
	var pct := int(round(absf(v) * 100.0))
	var sign_s := "+" if v >= 0.0 else "-"
	match eff:
		"armor":
			return "takes %d%% %s damage" % [pct, "less" if v >= 0.0 else "more"]
		"dodge":
			return "dodges %d%% of attacks" % pct
		_:
			return "%s%d%% %s" % [sign_s, pct, STAT_WORDS.get(eff, eff)]


## Lines for the forecast panel: [text, colour]
static func describe(field: Dictionary) -> Array:
	var out: Array = []
	if field.is_empty():
		return out
	var w: Dictionary = WEATHER.get(str(field["weather"]), WEATHER["clear"])
	out.append(["%s  ·  %s" % [str(field.get("wname", w["name"])), TIMES[str(field["time"])]["name"]], UI.CYAN])
	# (Dec 24: weather and time of day added up - Solara stood there twice)
	var sum := {}
	for e: Array in effects(field):
		var key := "%s|%s" % [str(e[0]), str(e[1])]
		sum[key] = float(sum.get(key, 0.0)) + float(e[2])
	for key: String in sum:
		var v := float(sum[key])
		if absf(v) < 0.005:
			continue
		out.append(["%s %s" % [_el_name(key.get_slice("|", 0)), _effect_text(key.get_slice("|", 1), v)], UI.GREEN if v >= 0.0 else UI.ORANGE])
	if w.has("burn"):
		out.append(["The ground burns: everyone without Sun or Solara loses %.1f%% health a second" % (float(w["burn"]) * 100.0), UI.ORANGE])
	return out


# ---------------------------------------------------------------- team bonuses
## Your elements on the board: [{el, count, tier (0 = none yet), name, desc}] (most first)
static func synergies(units: Array) -> Array:
	var count := {}
	for u in units:
		var seen := {}
		for e in u["species"]:
			if SYNERGIES.has(e) and not seen.has(e):
				seen[e] = true
				count[e] = int(count.get(e, 0)) + 1
	var out: Array = []
	for e in count:
		var c := int(count[e])
		var tier := 2 if c >= TIER_AT[1] else (1 if c >= TIER_AT[0] else 0)
		var d: Dictionary = SYNERGIES[e]
		out.append({"el": e, "count": c, "tier": tier, "name": d["name"],
			"desc": d["desc"][maxi(0, tier - 1)]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["count"]) > int(b["count"]))
	return out


# ---------------------------------------------------------------- in the combat
static func _apply(f: Dictionary, eff: String, v: float) -> void:
	match eff:
		"atk":
			f["atk"] *= maxf(0.1, 1.0 + v)
		"hp":
			var k := maxf(0.1, 1.0 + v)
			f["hp"] *= k
			f["max_hp"] *= k
		_:
			var fx: Dictionary = f["fx"]
			fx[eff] = float(fx.get(eff, 0.0)) + v


## Called by BattleSim.setup: the team bonuses (team 0 only), then the battlefield (both)
static func apply(fighters: Array, field: Dictionary) -> void:
	var mine: Array = []
	for f in fighters:
		if f["team"] == 0:
			mine.append(f["u"])
	for s: Dictionary in synergies(mine):
		var tier := int(s["tier"])
		if tier == 0:
			continue
		var d: Dictionary = SYNERGIES[s["el"]]
		for f in fighters:
			if f["team"] != 0 or not (f["u"]["species"] as Array).has(s["el"]):
				continue
			if d.has("hp"):
				_apply(f, "hp", float(d["hp"][tier - 1]))
			if d.has("atk"):
				_apply(f, "atk", float(d["atk"][tier - 1]))
			if d.has("fx"):
				_apply(f, str(d["fx"]), float(d["v"][tier - 1]))
	for e: Array in effects(field):
		var el := str(e[0])
		for f in fighters:
			var u: Dictionary = f["u"]
			if el == "umbra":
				if u.get("umbra", false):
					_apply(f, str(e[1]), float(e[2]))
				continue
			var sp: Array = u["species"]
			if sp.has(el):
				# (a hybrid feels the weather with the share of that element)
				_apply(f, str(e[1]), float(e[2]) / float(sp.size()))


## The burning ground of the Sun: health lost a second (0 if none) for a fighter
static func burn_rate(field: Dictionary, f: Dictionary) -> float:
	var w: Dictionary = WEATHER.get(str(field.get("weather", "")), {})
	if not w.has("burn"):
		return 0.0
	var sp: Array = f["u"]["species"]
	if sp.has("sun") or sp.has("solara") or f["u"].get("umbra", false):
		return 0.0
	return float(w["burn"])
