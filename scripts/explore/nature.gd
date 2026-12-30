class_name Nature
## (Dec 24) How the animals live: their temper towards you, what they do when you come too close,
## and what they feed on. Nothing on these worlds is there without a reason: where there is no
## liquid water nothing green grows, and the animals live on minerals, light, heat or lightning.

## Big or hunting animals that defend themselves:
## [how, health it costs you, how close is too close (m, on top of its size), what they do first]
const DANGER := {
	"moss_bear": ["charge", 46.0, 3.2, "rears up and growls"],
	"mushroom_boar": ["charge", 38.0, 3.0, "scrapes the ground and grunts"],
	"sail_elephant": ["charge", 48.0, 3.4, "spreads its sails and trumpets"],
	"leafmane_lion": ["pounce", 42.0, 3.6, "crouches and snarls"],
	"mane_prowler": ["pounce", 38.0, 3.2, "crouches and snarls"],
	"thorn_prowler": ["pounce", 36.0, 2.6, "raises its thorns"],
	"gloom_baboon": ["throw", 34.0, 4.5, "screams and picks up a fruit"],
	"storm_yak": ["charge", 44.0, 3.0, "sparks run over its horns"],
	"thunderback": ["charge", 40.0, 2.6, "crackles"],
	"arc_fox": ["pounce", 34.0, 2.2, "its fur stands up, crackling"],
	"basalt_ram": ["charge", 40.0, 3.0, "lowers its glowing horns"],
	"ember_wolf": ["pounce", 38.0, 3.6, "growls, smoke between its teeth"],
	"ash_hunter": ["pounce", 36.0, 3.0, "goes very still"],
	"drift_hulk": ["charge", 48.0, 3.2, "bellows and stamps the ice"],
	"frost_stag": ["charge", 38.0, 2.6, "lowers its antlers of ice"],
	"snow_lynx": ["pounce", 36.0, 3.0, "hisses with flat ears"],
	"glacia_gen_7": ["pounce", 34.0, 2.6, "clicks its mandibles"],
	"rockhorn_goat": ["charge", 34.0, 2.4, "taps the stone with its hoof"],
	"crater_maw": ["snap", 40.0, 1.6, "the sand begins to tremble"],
	"sun_lion": ["pounce", 42.0, 3.6, "its mane flares up"],
	"solara_gen_7": ["pounce", 36.0, 2.8, "goes very still"],
	"hyphal_stalker": ["pounce", 36.0, 3.0, "goes very still"],
}

const TEMPER_NAME := {"shy": "Shy - runs or flies off when you come near", "calm": "Calm - lets you come close, good to ride",
	"curious": "Curious - comes to look at you, but jumps back when you move fast", "danger": "Dangerous - keep your distance", "rooted": "Rooted - it never moves", "fish": "Quick - dives away from you"}
const TEMPER_COLOR := {"shy": "#efcc83", "calm": "#96c991", "curious": "#8ac4e4", "danger": "#ea6d50", "rooted": "#c0b3a0", "fish": "#8ac4e4"}
## these stay calm even when you walk up to them (you ride them)
const CALM := ["capybara", "twin_giraffe", "marsh_goose", "stiltcap", "sea_cow", "coral_deer", "woolly_trundler", "mirror_strider", "boulder_tick",
	"mossback_turtle", "mer_cow", "pebble_gen_2", "coil_runner", "sky_whale", "song_whale", "slag_grazer", "drift_bladder"]


static func temper(id: String, sp: Dictionary) -> String:
	if DANGER.has(id):
		return "danger"
	if CALM.has(id) or bool(sp.get("lazy", false)):
		return "calm"
	var loc := str(sp.get("genes", {}).get("loc", ""))
	if loc == "sessile":
		return "rooted"
	if str(sp["plan"]) == "swimmer" or str(sp["plan"]) == "jelly" or loc == "swim":
		return "fish"
	return "curious" if bool(sp.get("curious", false)) and absi(hash(id)) % 3 == 0 else "shy"


## What it lives on. The rule of each world first, special animals by name.
const DIET := {
	"capybara": "Grazes the shore grass and the soft reeds in the shallows.", "reef_crab": "Picks algae and scraps out of the reef.",
	"song_whale": "Filters clouds of plankton out of the open sea.", "sky_whale": "Sifts the haze of plankton that the wind lifts off the waves.",
	"kelp_otter": "Cracks shells on its belly while floating on its back.", "moss_bear": "Berries, roots, now and then an unlucky fish.",
	"sail_elephant": "Leaves and bark - a small tree a day.", "leafmane_lion": "Hunts skippers and young giraffes at dusk.", "mane_prowler": "Hunts at dusk in the high grass.",
	"mushroom_boar": "Digs for truffles under the giant caps.", "crater_maw": "Lies under the dust and swallows whatever walks over it.",
	"rockhorn_goat": "Licks salts off the crater walls.", "gravel_fox": "Hunts dust skippers by the tremor of their hops.", "boulder_tick": "Drills into boulders for traces of iron.",
	"drift_hulk": "Breaks the crust of the ice and eats the frozen algae of an older age.", "frost_stag": "Scrapes mineral frost off the rocks.", "snow_lynx": "Hunts snowpuffs in the drifts.",
	"woolly_trundler": "Licks salt out of the ice; its fur traps the warmth.", "storm_yak": "Drinks lightning: its horns are its mouth.", "arc_fox": "Steals the charge of sleeping grazers.",
	"basalt_ram": "Cracks fresh lava crust and eats the sulphur in it.", "ember_wolf": "Hunts slag grazers across the hot ash.", "slag_grazer": "Grazes metal beads along the lava rivers.",
	"magma_beetle": "Rolls balls of warm slag to its young.", "sun_lion": "Basks by day and hunts gazelles in the blue hour.", "mirror_gazelle": "Lives on light: its flanks focus the sun.",
	"mirror_strider": "Lives on light, and turns with the sun all day.", "prism_stag": "Splits the sunlight and eats only the blue.",
}
const DIET_RULE := {
	"pebble": ["Grinds stone dust and keeps the metals.", "Lives on starlight: its skin turns radiation into food.", "Eats the thin mineral crust that grows on shaded rocks.", "Sleeps for years and eats the dust of a fresh meteor."],
	"glacia": ["Scrapes salts and frozen algae out of old ice.", "Taps the warmth of the hidden sea below the ice.", "Lives on the faint light under the snow.", "Hunts by the warmth of its prey."],
	"mycelia": ["Lives on spores and the sugar of the fungus threads.", "Lets fungi grow on its back and eats them.", "Drinks the fog that rises out of the hollows."],
	"aquora": ["Lives on algae and tiny shrimps.", "Combs plankton out of the current.", "Nibbles at sea grass and sponges."],
	"verdis": ["Eats leaves, nectar and fallen fruit.", "Drinks dew from the big leaves and eats insects.", "Feeds on roots and seeds."],
	"ferrum": ["Lives on the heat of the ground.", "Eats sulphur and iron out of cooling lava.", "Filters glowing ash out of the wind."],
	"voltara": ["Lives on static charge out of the air.", "Licks the salts that lightning leaves in the rock.", "Follows the storms and drinks from them."],
	"solara": ["Lives on sunlight, like a leaf that can walk.", "Eats the glass that the sun melts out of the sand.", "Hunts in the shade and hides from noon."],
}


static func diet(id: String, planet: String) -> String:
	if DIET.has(id):
		return DIET[id]
	var l: Array = DIET_RULE.get(planet, ["Nobody knows yet what it lives on."])
	return l[absi(hash(id)) % l.size()]


## Weight guess from its size (kg)
static func weight(sp: Dictionary) -> float:
	var s := float(sp["size"]) * Wildlife.SCALE
	var k := 240.0 if str(sp["plan"]) in ["walker", "hopper", "crawler", "tripod", "swimmer"] else (6.0 if str(sp["plan"]) in ["floater", "gasbag", "jelly"] else 90.0)
	return maxf(k * s * s * s, 0.002)


# ================================================================== how hard an animal is to get
## (Dec 25) The better an animal is for the fusion lab, the rarer it is or the harder it is to catch.
## Every planet's animals are ranked by how hard they are to get: rare ones, dangerous ones, fast
## ones, those that fly, dive or dig. The rank gives the chance they bring to a fusion (25 % .. 92 %,
## AnimalTraits.fusibility) and how many orbs it takes (1 .. 3).
static var _rank := {}            # species id -> 0 (easy, common) .. 1 (the hardest of its planet)
static var _ranked := {}


static func effort(id: String, sp: Dictionary, weight: float) -> float:
	var w := weight * (0.25 if bool(sp.get("rare", false)) else 1.0)
	var s := clampf(0.78 - log(maxf(w, 0.25)) / log(2.0) * 0.24, 0.0, 1.15) * 0.42
	var tm := temper(id, sp)
	s += float({"danger": 0.34, "fish": 0.18, "shy": 0.14, "curious": 0.05, "calm": 0.0}.get(tm, 0.0))
	var loc := str((sp.get("genes", {}) as Dictionary).get("loc", ""))
	var plan := str(sp["plan"])
	if plan in ["flyer", "skimmer"] or loc == "wing":
		s += 0.17
	elif loc == "burrow":
		s += 0.16
	elif plan in ["floater", "gasbag"] or loc in ["hover", "climb"]:
		s += 0.06
	s += 0.11 * clampf((float(sp.get("speed", 1.0)) - 1.0) / 2.5, 0.0, 1.0)
	var size := float(sp.get("size", 1.0))
	if size < 0.32:
		s += 0.05
	if tm == "danger":
		s += 0.03 * clampf(size, 0.0, 5.0)
	elif size > 5.0:
		s += 0.1
	return s


static func _rank_planet(pid: String) -> void:
	_ranked[pid] = true
	var l: Array = []
	for e: Array in Biomes.planet_species(pid):
		var id := str(e[0])
		var sp: Dictionary = Biomes.species(id)
		if temper(id, sp) == "rooted" or l.any(func(x: Array) -> bool: return x[0] == id):
			continue
		l.append([id, effort(id, sp, float(e[1]))])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1] if a[1] != b[1] else a[0] < b[0])
	for i in l.size():
		if not _rank.has(l[i][0]):
			_rank[l[i][0]] = i / maxf(1.0, l.size() - 1.0)


## 0 = easy to get .. 1 = the hardest animal of its planet
static func rank(id: String) -> float:
	if not _rank.has(id):
		if id.contains("_gen_"):
			var own := id.get_slice("_gen_", 0)
			if not _ranked.has(own):
				_rank_planet(own)
		else:
			for p: String in Biomes.ALL:
				if not _ranked.has(p):
					_rank_planet(p)
				if _rank.has(id):
					break
		if not _rank.has(id):
			_rank[id] = 0.0          # (rooted animals: can't be caught)
	return float(_rank[id])


## How many orbs it takes: the glass cracks and the animal breaks free until the last one holds
static func orbs_needed(id: String) -> int:
	var r := rank(id)
	return 3 if r >= 0.85 else (2 if r >= 0.5 else 1)


## The hardest animals of a planet, the hardest first
static func hardest(pid: String, n: int) -> Array:
	if not _ranked.has(pid):
		_rank_planet(pid)
	var l: Array = []
	for e: Array in Biomes.planet_species(pid):
		var id := str(e[0])
		if not l.has(id) and rank(id) > 0.0:
			l.append(id)
	l.sort_custom(func(a: String, b: String) -> bool: return rank(a) > rank(b))
	return l.slice(0, n)
