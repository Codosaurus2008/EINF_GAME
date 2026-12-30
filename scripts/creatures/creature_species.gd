class_name CreatureSpecies
extends RefCounted
## (Dec 24) One fighting creature per planet. Whatever three animals you fuse: a planet always gives
## its own species (your animals decide the TRAITS it is born with, not how it looks), so you know a
## creature at first sight. Inheritance happens where it belongs, in hybreeding: a hybrid takes its
## body from one parent, its head from the other, and wings, tail and skin from both.
##
## parts: body, head, wings, tail -> an animal of that planet ("" = none). "species*1.3" = size.

const ALL := {
	"pebble": {"name": "Cragram", "front": "Crag", "back": "ram", "parts": {"body": "gravel_grazer", "head": "rockhorn_goat*1.2", "wings": "", "tail": ""},
		"lore": "A walking boulder with the head of a mountain goat. It says no by lowering its horns."},
	"glacia": {"name": "Rimetusk", "front": "Rime", "back": "tusk", "parts": {"body": "drift_hulk", "head": "", "wings": "", "tail": ""},
		"lore": "A mammoth that carries its own winter on its back."},
	"mycelia": {"name": "Capwarden", "front": "Cap", "back": "warden", "parts": {"body": "shroomback", "head": "", "wings": "", "tail": ""},
		"lore": "Under the great red cap it is always five degrees warmer. It lets nobody in."},
	"aquora": {"name": "Tidewink", "front": "Tide", "back": "wink", "parts": {"body": "tidehopper", "head": "", "wings": "", "tail": "mer_cow*1.4"},
		"lore": "It blinks with its two lamps. Whoever blinks back is lunch."},
	"verdis": {"name": "Stiltmane", "front": "Stilt", "back": "mane", "parts": {"body": "leafmane_lion", "head": "stilt_frog*1.3", "wings": "", "tail": ""},
		"lore": "Half lion, half frog. It hunts by staring over the ferns with its eyes on stalks."},
	"ferrum": {"name": "Emberfang", "front": "Ember", "back": "fang", "parts": {"body": "ember_wolf", "head": "", "wings": "ferrum_gen_8*0.5", "tail": ""},
		"lore": "It flies badly and lands on fire. Both on purpose."},
	"voltara": {"name": "Stormcolt", "front": "Storm", "back": "colt", "parts": {"body": "coil_runner", "head": "rod_grazer*1.15", "wings": "volt_moth*1.2", "tail": ""},
		"lore": "Lightning strikes it twice a day. It counts on that."},
	"solara": {"name": "Heliolion", "front": "Helio", "back": "lion", "parts": {"body": "sun_lion", "head": "prism_stag*1.35", "wings": "", "tail": ""},
		"lore": "At noon its antlers throw a rainbow on the sand."},
}
const PARTS := ["body", "head", "wings", "tail"]


static func name_of(planet_id: String) -> String:
	return str(ALL[planet_id]["name"]) if ALL.has(planet_id) else "Creature"


static func lore_of(planet_id: String) -> String:
	return str(ALL[planet_id]["lore"]) if ALL.has(planet_id) else ""


## What a creature is called: Stiltmane - or, for hybrids, the front of whoever gave the head and the
## back of whoever gave the body (Rimetusk + Emberfang = Rimefang)
static func label(u: Dictionary) -> String:
	var els: Array = u.get("species", [])
	if els.is_empty() or not ALL.has(str(els[0])):
		return ""
	if els.size() == 1:
		return name_of(str(els[0]))
	var p := parts_of(u)
	var pb := planet_of(str(p["body"]))
	var ph := planet_of(str(p["head"]))
	if pb == "":
		pb = str(els[0])
	if ph == "" or ph == pb:
		for e: String in els:
			if e != pb:
				ph = e
				break
	var mid := ""
	for e: String in els:
		if e != pb and e != ph and ALL.has(e):
			mid += str(ALL[e]["front"]).to_lower() if mid != "" else "-" + str(ALL[e]["front"]).to_lower()
	return "%s%s%s" % [ALL[ph]["front"], mid + "-" if mid != "" else "", ALL[pb]["back"]]


## Which planet's species a body part comes from ("" = nobody's)
static func planet_of(part: String) -> String:
	var id := part.get_slice("*", 0)
	for p: String in ALL:
		for q: String in (ALL[p]["parts"] as Dictionary).values():
			if q.get_slice("*", 0) == id:
				return p
	return ""


static func of_planet(planet_id: String) -> Dictionary:
	var e: Dictionary = ALL.get(planet_id, ALL["pebble"])
	return (e["parts"] as Dictionary).duplicate()


## The body parts of a creature. A hybrid remembers what it inherited ("parts"); hybrids from
## before get theirs worked out from their elements, always the same way
static func parts_of(u: Dictionary) -> Dictionary:
	var els: Array = u.get("species", [])
	if els.size() <= 1:
		return of_planet(str(els[0]) if not els.is_empty() else "pebble")
	var have: Dictionary = u.get("parts", {})
	if not have.is_empty() and str(have.get("body", "")) != "":
		if str(have.get("tail", "")).begins_with("mask_monkey"):     # (Dec 26: that was a stub of 13 triangles)
			have["tail"] = "leafmane_lion"
		return have
	var rng := RandomNumberGenerator.new()
	rng.seed = int(u.get("id", 0)) * 7717 + 13
	var o := of_planet(str(els[0]))
	for i in range(1, els.size()):
		o = cross(o, of_planet(str(els[i])), rng)
	return o


static func _full(p: Dictionary, k: String) -> String:
	# (a species that keeps the head of its body animal: that animal's head)
	var v := str(p.get(k, ""))
	return str(p["body"]).get_slice("*", 0) if v == "" and k == "head" else v


## A child of two: body of one, head of the other - you can see both at once. Wings and tail come
## from whoever has them
static func cross(a: Dictionary, b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var x := a
	var y := b
	if rng.randf() < 0.5:
		x = b
		y = a
	var o := {"body": str(x["body"]), "head": _full(y, "head"), "wings": "", "tail": ""}
	for k: String in ["wings", "tail"]:
		var p := str(x.get(k, ""))
		var q := str(y.get(k, ""))
		# (rather from the one that already gave the head: then the body is not the only thing of the other)
		o[k] = q if q != "" else p
	# nobody has a tail of its own: the tail of the head's animal, so that its other end shows it too
	if str(o["tail"]) == "":
		o["tail"] = str(y["body"]).get_slice("*", 0)
	return o


## As the list the Chimera is built from
static func dna(u: Dictionary) -> Array:
	var p := parts_of(u)
	var out: Array = []
	for k: String in PARTS:
		if str(p.get(k, "")) != "":
			out.append("%s:%s" % [k, p[k]])
	return out


## Same look = same key: all creatures of a planet share one picture
static func look_key(u: Dictionary) -> String:
	var els: Array = u.get("species", [])
	var who := "-" if els.size() <= 1 else str(u.get("id", 0))
	return "%s|%s|%s" % [who, ",".join(els), ",".join(AnimalTraits.dna_of(u))]


## In words, for the creature's card
static func describe(u: Dictionary) -> String:
	var els: Array = u.get("species", [])
	if els.size() <= 1:
		return "%s of %s" % [name_of(str(els[0])), planet_name(str(els[0]))]
	var p := parts_of(u)
	var o: Array = []
	for k: String in PARTS:
		var v := str(p.get(k, ""))
		var pl := planet_of(v)
		if v != "":
			o.append("%s of the %s" % [k, name_of(pl)] if pl != "" else "%s of the %s" % [k, str(Biomes.species(v.get_slice("*", 0)).get("name", "?"))])
	return ", ".join(o)


static func planet_name(planet_id: String) -> String:
	var i := Game.planet_index(planet_id)
	return str(Game.planet(i)["name"]) if i >= 0 else planet_id.capitalize()
