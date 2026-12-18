class_name PlanetDev
extends RefCounted
## Data for developing freed planets (first draft): building types and example quests.
## The landscapes are in explore/biomes.gd. The player's progress (buildings, discoveries,
## where you stood) is stored in Game.planet_dev and saved with the game.
## Planet names, colours etc. come from Game.PLANETS.

## Number of building sites on every planet (placed on the round planet by SphereWorld)
const SITE_COUNT := 3

## Building types. Add new ones here (food mines, labs ...) - the planet screen lists them all.
## "price" can later hold several currencies; for now gem mines cost gems.
const BUILDINGS := {
	"shard_mine": {
		"name": "Shard Mine",
		"price": {"kits": 1},
		"desc": "Drills for shards - the crystals your ship turns into creature power. Built with mine equipment bought on your ship. Each planet's mine gives about twice as much as the one on the planet before. The planet's danger can wreck it - where you set it up matters. Once full it stops until you collect.",
	},
}

## Each planet's danger. Nothing tells the player how to keep the mine safe - only what
## happened, so they learn by experience where a mine survives (see SphereWorld.mine_safety):
## [name, what happened when it wrecked the mine, what happened when the mine held]
const HAZARDS := {
	"pebble": ["Meteor shower", "Glowing rocks streaked in low and flat over the open plains - one smashed straight into your shard mine.",
		"Glowing rocks streaked low across the plains and burst on the ground - none reached your shard mine."],
	"glacia": ["Blizzard", "The storm howled across the open snowfields and buried your shard mine in ice. Its drill froze and cracked.",
		"The storm howled over the snowfields, but your shard mine stayed out of the worst of the wind."],
	"mycelia": ["Spore bloom", "Heavy spore clouds crept along the ground, pooled in the low places and clogged your shard mine.",
		"Heavy spore clouds crept along the ground and pooled in the low places - your shard mine kept running."],
	"aquora": ["Tsunami", "A wall of sea water rolled over the land and flooded your shard mine.",
		"A wall of sea water rolled over the shore - it didn't reach your shard mine."],
	"verdis": ["Wild growth", "Overnight the vines and roots of the nearby trees grew over your shard mine and tore it apart.",
		"The jungle grew wildly overnight - but nothing grew where your shard mine stands."],
	"ferrum": ["Ember storm", "Burning ash blew across the open ground and set your shard mine on fire.",
		"Burning ash blew across the open ground - the big rocks round your shard mine caught the embers."],
	"voltara": ["Lightning storm", "A bolt struck your shard mine - it stood higher than anything around it.",
		"Lightning struck the hilltops all around - your shard mine wasn't hit."],
	"solara": ["Blazing heat", "The sun cooked the machinery of your shard mine standing in the open.",
		"The heat was terrible, but your shard mine stayed cool enough."],
}

## Example quests per planet (title, description, reward placeholder). No logic yet.
const QUESTS := {
	"pebble": [
		["Grazer Trail", "Follow a Gravel Grazer and find out which rocks it licks.", "Reward: to be announced"],
		["Warm Metal", "Find out why the strange ore vein is warm on a frozen asteroid.", "Reward: to be announced"],
		["Floating Stones", "Measure the floating rocks near the craters.", "Reward: to be announced"],
	],
	"glacia": [
		["Lost Snowpuff", "A young Snowpuff got lost near the glaciers. Bring it home.", "Reward: to be announced"],
		["Something in the Ice", "Investigate the huge frozen air bubble.", "Reward: to be announced"],
		["Strider Crossing", "Watch the Frost Striders cross a frozen lake.", "Reward: to be announced"],
	],
	"mycelia": [
		["Spore Count", "Collect glowing spores from three giant mushrooms.", "Reward: to be announced"],
		["Heart of the Roots", "Find out what feeds the Root Heart.", "Reward: to be announced"],
		["Sick Shroomback", "The mushroom on a Shroomback is wilting. Help it.", "Reward: to be announced"],
	],
	"aquora": [
		["Crab Treasure", "The Reef Crabs hide shiny things. What are they collecting?", "Reward: to be announced"],
		["Leap Watch", "Watch a Sky Ray leap out of the water three times.", "Reward: to be announced"],
		["Glowing Pool", "Take a sample from the tide pool.", "Reward: to be announced"],
	],
	"verdis": [
		["Hide and Seek", "Find a Leaf Stalker before it notices you.", "Reward: to be announced"],
		["Sweet Scent", "Find out which creatures visit the giant flower.", "Reward: to be announced"],
		["Seed in Amber", "Free the seed trapped in the amber sap.", "Reward: to be announced"],
	],
	"ferrum": [
		["Beetle Bath", "Find where the Magma Beetles bathe in lava.", "Reward: to be announced"],
		["Eternal Fire", "Investigate the fire inside the old forge ruin.", "Reward: to be announced"],
		["Geyser Clock", "Time the eruptions of the steam geysers.", "Reward: to be announced"],
	],
	"voltara": [
		["Storm Herd", "Follow a herd of Rod Grazers to the hills during a storm.", "Reward: to be announced"],
		["Lightning Glass", "Find fulgurite where lightning struck.", "Reward: to be announced"],
		["Moth Signal", "Watch the Volt Moths before lightning strikes.", "Reward: to be announced"],
	],
	"solara": [
		["Rainbow Antlers", "Get close to a Prism Stag without scaring it away.", "Reward: to be announced"],
		["Too Bright", "Find a way to look into the Sun Prism.", "Reward: to be announced"],
		["Glass Garden", "Find where the glass flowers grow.", "Reward: to be announced"],
	],
}


static func has_world(planet_id: String) -> bool:
	return Biomes.ALL.has(planet_id)
