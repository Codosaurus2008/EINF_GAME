class_name AnimalTraits
extends RefCounted
## What a planet animal "gives" to a genmodded fighting creature: its body plan and its most
## striking features (horns, ears, mouth, back, tail, eye count, colours). Read from the
## animal's species data (Biomes): the fable beasts' recipe, the hand-made models, the simple
## body plans and the generated alien genes. CreatureForge grafts these onto the creature.
##
##   plan:  quad | tall | bulky | long | hopper | swim | fly | crawl | float | radial
##   horns: antlers | ram | crystal | coral | unicorn | twin | bulbs
##   ears:  pointy | round | long | tufted | antennae | frill
##   mouth: snout | beak | tusks | mandibles | tendrils | proboscis
##   back:  shell | spikes | crystals | mushrooms | moss | plates | shag | mane | leaves | fin |
##          sail | wings | sac
##   tail:  brush | flame | fluke | fan | thin | stub | twin

## Hand-made animal models -> their traits
const MODELS := {
	"capybara": {"plan": "bulky", "ears": "round", "mouth": "snout"},
	"baboon": {"plan": "quad", "ears": "round", "mouth": "snout", "tail": "twin", "arms": true},
	"toucan": {"plan": "fly", "mouth": "beak", "tail": "fan", "back": "wings"},
	"dolphin": {"plan": "swim", "mouth": "snout", "back": "fin", "tail": "fluke"},
	"reef_fish": {"plan": "swim", "back": "fin", "tail": "fan"},
	"sea_turtle": {"plan": "swim", "back": "shell", "tail": "stub"},
	"odd_frog": {"plan": "hopper", "ears": "frill", "eyes": 2},
	"twin_giraffe": {"plan": "tall", "horns": "bulbs", "eyes": 4},
	"sail_elephant": {"plan": "bulky", "back": "sail", "mouth": "tusks", "ears": "round"},
	"sea_cow": {"plan": "swim", "tail": "fluke", "mouth": "snout"},
	"mer_cow": {"plan": "swim", "tail": "fluke", "horns": "twin"},
	"shell_rabbit": {"plan": "hopper", "back": "shell", "ears": "long"},
	"bubble_bunny": {"plan": "hopper", "back": "sac", "ears": "long"},
	"giant_fly": {"plan": "fly", "back": "wings", "eyes": 6, "mouth": "proboscis"},
	"woolly_giant": {"plan": "bulky", "back": "shag", "horns": "ram"},
}

const PLANS := {"walker": "quad", "hopper": "hopper", "flyer": "fly", "swimmer": "swim", "crawler": "crawl",
	"gasbag": "float", "floater": "float", "tripod": "tall", "skimmer": "fly", "jelly": "float"}

const LOCS := {"legs": "quad", "swim": "swim", "wing": "fly", "radial": "radial", "hover": "float",
	"burrow": "crawl", "climb": "quad", "sessile": "radial", "crawl": "crawl"}

static var _cache := {}


## The traits of one animal species (cached)
static func of(species_id: String) -> Dictionary:
	if _cache.has(species_id):
		return _cache[species_id]
	# generated alien species are made when their planet's list is first asked for
	if species_id.contains("_gen_") and not Biomes.generated.has(species_id):
		Biomes.planet_species(species_id.get_slice("_gen_", 0))
	var sp := Biomes.species(species_id)
	var t := {"id": species_id, "name": str(sp.get("name", species_id)), "plan": "quad", "horns": "", "ears": "",
		"mouth": "", "back": "", "tail": "", "eyes": 2, "marks": 0, "arms": false,
		"col": Color(sp.get("color", Color("#8a7a66"))), "acc": Color(sp.get("accent", Color("#ffb347"))),
		"glow": bool(sp.get("glow", false))}
	var model := str(sp.get("model", ""))
	var plan := str(sp.get("plan", "walker"))
	if model == "beast":
		var b: Dictionary = sp.get("beast", {})
		var leg := float(b.get("leg", 0.26))
		var girth := float(b.get("girth", 0.15))
		t["plan"] = "tall" if leg >= 0.32 else ("bulky" if girth >= 0.17 else ("long" if leg <= 0.14 else "quad"))
		var h := str(b.get("horns", "none"))
		t["horns"] = "" if h == "none" else h
		t["ears"] = str(b.get("ears", "pointy"))
		t["mouth"] = "tusks" if bool(b.get("tusks", false)) else ("snout" if float(b.get("snout", 0.1)) > 0.11 else "")
		var bk := str(b.get("back", "none"))
		t["back"] = "" if bk == "none" else bk
		var mane := str(b.get("mane", ""))
		if mane != "" and t["back"] == "":
			t["back"] = "leaves" if mane == "leaves" else "mane"
		t["tail"] = str(b.get("tail", "thin"))
		t["marks"] = int(b.get("marks", 0))
		if b.has("glow"):
			t["acc"] = Color(b["glow"])
	elif MODELS.has(model):
		var md: Dictionary = MODELS[model]
		for k: String in md:
			t[k] = md[k]
	elif plan == "xeno":
		var g: Dictionary = sp.get("genes", {})
		t["plan"] = LOCS.get(str(g.get("loc", "legs")), "quad")
		if str(g.get("loc", "")) == "legs" and int(g.get("legs", 4)) <= 3:
			t["plan"] = "tall"
		var arm := str(g.get("armor", "none"))
		t["back"] = {"shell": "shell", "crystals": "crystals", "plates": "plates", "spines": "spikes"}.get(arm, "")
		var mo := str(g.get("mouth", "none"))
		t["mouth"] = mo if mo in ["mandibles", "tendrils", "proboscis"] else ""
		t["eyes"] = int(g.get("eyes", 2))
		if t["plan"] == "fly":
			t["back"] = "wings"
		elif t["plan"] == "swim":
			t["tail"] = "fan"
		elif t["plan"] == "float" and t["back"] == "":
			t["back"] = "sac"
		var cols: Array = g.get("colors", [])
		if cols.size() >= 4:
			t["col"] = Color(cols[0])
			t["acc"] = Color(cols[3])
		t["glow"] = true
	else:
		t["plan"] = PLANS.get(plan, "quad")
		if t["plan"] == "quad" and float(sp.get("size", 1.0)) >= 3.0:
			t["plan"] = "bulky"
		t["ears"] = str(sp.get("ears", ""))
		var back := str(sp.get("back", ""))
		t["back"] = {"fur": "shag", "crystals": "crystals", "spikes": "spikes", "plates": "plates"}.get(back, "")
		var horns: Variant = sp.get("horns", "")
		if typeof(horns) == TYPE_STRING and str(horns) != "":
			t["horns"] = str(horns)
		elif typeof(horns) == TYPE_INT and int(horns) > 0:
			t["horns"] = "twin"
		var tl: Variant = sp.get("tail", "")
		if typeof(tl) == TYPE_BOOL and bool(tl):
			t["tail"] = "thin"
		elif typeof(tl) == TYPE_STRING:
			t["tail"] = str(tl)
		t["eyes"] = int(sp.get("eyes", 2))
		if t["plan"] == "fly":
			t["back"] = "wings"
		elif t["plan"] == "swim" and t["back"] == "":
			t["back"] = "fin"
			t["tail"] = "fluke"
		elif t["plan"] == "float" and t["back"] == "":
			t["back"] = "sac"
	_cache[species_id] = t
	return t


## How well a species takes to the fusion (0.25 .. 0.92). (Dec 25) What is easy to have is worth
## little: the harder an animal is to find and to catch, the better it fuses (Nature.rank).
static func fusibility(species_id: String) -> float:
	return 0.25 + 0.67 * pow(Nature.rank(species_id), 1.15)


static func fuse_word(species_id: String) -> String:
	var f := fusibility(species_id)
	return "Excellent" if f >= 0.78 else ("Good" if f >= 0.58 else ("Fair" if f >= 0.42 else "Poor"))


## Animals that live on a planet (for the default DNA of creatures that were not genmodded)
static func animals_of(planet_id: String) -> Array:
	var out: Array = []
	if not Biomes.ALL.has(planet_id):
		return out
	for e: Array in Biomes.planet_species(planet_id):
		out.append(str(e[0]))
	return out


## The DNA of a creature: its genmod animals, or (creatures from before genmodding, folk that
## joined, hybrids) animals picked from its elements' planets by its id - so every creature
## shows animal traits of every element it has
static func dna_of(u: Dictionary) -> Array:
	return CreatureSpecies.dna(u)        # (Dec 24: one species per planet; hybrids inherit)


static func genes_of(u: Dictionary) -> Array:
	var dna: Array = u.get("dna", [])
	if not dna.is_empty():
		return dna
	var out: Array = []
	var els: Array = u.get("species", [])
	var per := 3 if els.size() == 1 else 2
	var rng := RandomNumberGenerator.new()
	rng.seed = int(u.get("id", 0)) * 7717 + 13
	for e: String in els:
		var pool := animals_of(e)
		# (Dec 24: the first parent gives the body - best one that stands on legs)
		var legged: Array = []
		for id: String in pool:
			if str(of(id)["plan"]) in ["quad", "bulky", "tall", "hopper"]:
				legged.append(id)
		for i in per:
			if pool.is_empty():
				break
			if i == 0 and out.is_empty() and not legged.is_empty():
				out.append(legged[rng.randi() % legged.size()])
				continue
			out.append(pool[rng.randi() % pool.size()])
	return out


## Names of the animals in a creature (for the creature window)
static func names(dna: Array) -> String:
	var n: Array = []
	for s: String in dna:
		n.append(str(of(s)["name"]))
	return ", ".join(n)
