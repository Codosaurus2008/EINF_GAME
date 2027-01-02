# Sunward

You are the last pilot of an old research ship in a solar system that is getting darker. A shadow has no
light of its own. The **Umbra** live by standing between the worlds and the Sun, and they use the animals
for what they can do: the ice armour of Glacia, the healing of Aquora, the lightning of Voltara. Some
animals got away. They came to **Pebble**, the lonely rock at the edge that the Umbra overlooked - and
would not leave your ship again.

So you fly: free one planet after the other, all the way in to the Sun.

Made in Godot 4.7 (Compatibility renderer), everything in GDScript. The look: a space programme of the
eighties, thirty years in service - enamel, bakelite, chipped paint, orange, red and grey.

**Website and download for Windows, Mac and Linux: <https://codosaurus2008.github.io/EINF_GAME/>**

A new player first sees the **prologue** (37 seconds, *Space* skips it; the first page has a button for it).

## Start
In Godot 4.7: **Import**, choose `project.godot`, press **F5**.
After an update, restart Godot once so that it reads the new files. The first start after an update shows
a board of lamps for a moment: your graphics driver prepares the new surfaces, once (*Space*: later).

## How it goes
1. **Free a planet** - take creatures from the shop, put them on your side of the arena, click the one you want to be.
   Then you fight yourself, from the bottom up, between rocks, crates and tall grass: you steer one creature, all the
   others, yours and the Umbra's, think for themselves. Win 4 combats before you lose 3.
   (On Pebble there is a *Training ground* where nothing can be lost.)
2. **Land on it** - in the cockpit of your capsule. Open the door and step out.
3. **Catch animals** - throw bio-orbs. Shy ones run, big ones charge.
4. **Fuse** - three animals of a planet become one fighting creature with its element.
5. **Build a shard mine** - shards pay for levels, fusions, armour and more mines.
6. **Orders** (J on a planet, *Orders* in the top bar) - more shards: a ration card with one stamp a day,
   three orders a day, wanted animals on every planet, a long programme.
7. **Hybreed** - two creatures from level 4 on become a hybrid with the elements of both (up to 4). Hybrids
   win battles: nothing else makes a creature so strong. Levels make breeding more likely to work, they do
   not make a creature stronger.
8. **Armour** - carry three different animals of a planet up to the ship and you can make its piece.
9. On to the next planet, one step closer to the Sun.

**Friends** (top bar): choose a call sign, swap codes, light a torch on each other's ships (each makes fusions and
hybrids 3 % more likely for a day, up to five), fight the team a friend has left behind (both sides are made equally
strong), send one of six messages. Only this page needs the internet; planets, animals and films are in the game.

**The harder an animal is to find and to catch, the better it fuses** (25% to 92%). Strong ones crack the
glass: it takes two or three orbs in a row. A dangerous animal knocks you out with three hits; you heal
slowly, faster in your capsule.

## How long it takes
An egg needs hours, and the clock tells you whether it worked: a copy of a parent 20 min to 2 h 20, two
elements 1 h 15 to 6 h 30, three 9 to 13 h, four 20 to 24 h. Fusions take 8 min to 2 h 30 (the very first
one 40 seconds). Shards finish either at once. A new player starts with 60 shards; with two visits a day
it is about three weeks to the Sun (`tools/economy.py` in the developer's workshop plays it through).

**Players from before December 25 keep the test settings**: endless shards, everything in seconds. To play the real game, make a new player (Esc, *Switch player*).

## The system (from outside to the Sun)
| Planet | What its animals can do | Strength in battle |
|---|---|---|
| Pebble (asteroid, home) | make do with anything | Improvise: +8% attack for every different element in the team |
| Glacia (ice) | grow armour of ice | Frost Armor: takes 25% less damage |
| Mycelia (fungus) | live with poison | Poison: 33% extra damage over 3 s |
| Aquora (ocean) | wounds close by themselves | Healing Waters: heals the weakest friend every 3 s |
| Verdis (jungle) | nobody sees them coming | Ambush: after a rest or out of tall grass the first attack hits twice as hard |
| Ferrum (iron and lava) | hit through any armour | Heavy Shot: ignores armour, +20% damage |
| Voltara (storms) | store lightning | Chain Lightning: hits jump to one more enemy |
| Solara (light) | keep the light | Sunbeam: 25% chance of double damage |
| The Sun | - | Radiance: 28% extra damage by burning |

## The battle
Every creature has three attacks that fill up again, and a **strength** it uses itself when its dial is full
(hits fill it): a wall of scrap, a burst of ice, a cloud of spores, a spring tide, a leap, a siege shot, a thunder
chain, a sunray. Hybrids take turns with the strengths of their elements, and only they have a **hypercharge**: for
some seconds faster and stronger, with all their strengths at once.

| | Health | Attack | costs |
|---|---|---|---|
| 1 element | x1 | x1 | 1 coin |
| 2 elements | x1.95 | x1.58 | 2 coins |
| 3 elements | x3.1 | x2.15 | 3 coins |
| 4 elements | x4.5 | x2.7 | 4 coins |

The level of a creature costs nothing there. *Rotate* turns the shop over for one coin.

**Veils.** From Mycelia on the Umbra wear veils that let almost nothing through, until somebody tears them who
carries the right element - in every combat another one, on the Sun all eight. So every planet counts. The Umbra
are as strong as the best creatures one can have by then.

Rocks stop everything, crates break, nobody sees you in tall grass, shots fly over water and lava. Whoever is not
hurt for three seconds heals. After 55 seconds the light goes out from the edges to the middle.

The eight pieces of **armour** exist once each, one for a creature: shield, ice mail, spores when badly hurt, healing,
speed and hiding, attack, a faster strength, a longer hypercharge.

Every planet has **one creature species** of its own. Where and when you catch an animal (storm, night,
deep water, a mountain) gives the creature a small trait. What the parents look like shows in hybrids.

## Two disasters on every planet
| Planet | The one you expect | The strange one |
|---|---|---|
| Pebble | Meteor storm: down into a deep crater | Moonquake: out into the open |
| Glacia | Killer blizzard: into the ice hollow | Ice geysers: keep off the glowing cracks |
| Mycelia | Spore fog: climb above it | Bat swarm: lamp off, stand still |
| Aquora | Tsunami: up the rock island | Waterspout: run, or hide under a tree from the fish |
| Verdis | Monsoon flood: above the water | Stampede: behind a thick tree |
| Ferrum | Fire storm: into the hollow | Eruption: out of the glowing circles |
| Voltara | Electric storm: into the hollow | Ball lightning: don't move |
| Solara | Sandstorm: into the hollow | Solar flare: into the shade |

## Keys
**In a battle**
| Key | What it does |
|---|---|
| W A S D or the arrows | run |
| Space or left button | attack (hold): your creature aims by itself |
| E or right button | its strength; when the gold ring is full, the hypercharge (hybrids) |
| Q / F | steer another creature / call the others to you |

**On foot**
| Key | What it does |
|---|---|
| W A S D, mouse | walk, look |
| Shift / Ctrl / Space | run / sneak / jump (also on an animal's back) |
| 1 or K | hand: throw an orb, open the capsule door, crates |
| L or right mouse button | zoom while held (tap L: stays on); mouse wheel: how far |
| 2 | scanner |
| 3 | ride the animal in front of you, get off again |
| 4 | whistle: your animals come |
| 5 | lamp: automatic, on, off |
| 6 | navigator (Shift: on / off) |
| 7 | shard mine |
| 8 or H | field guide |
| J | orders: what pays shards today |
| 9 | capsule: leave, or show where it is |
| 0 | fusion lab, at the capsule |
| Mouse wheel, left click | choose a tool, use it |
| V / R | camera first / third person, repair the capsule |

**In the capsule:** look around with the mouse, 1 presses what you look at. The dial chooses where you
fly, the red button takes you there. **Space** skips the films of the landing and the way up.

**Everywhere:** F1 help, F11 full screen, Esc menu (also: sound, picture, speed of the mouse, other keys, earlier versions of your game, report a problem), Backspace back to the galaxy map.

**For testing:** F3 frames per second, F7 time runs faster, F8 next weather, F9 10 gems (editor only),
F12 screenshot.

## Where things are
| File | What it does |
|---|---|
| `scripts/game.gd` | all rules and numbers, planets, saving |
| `scripts/main.gd` | changes between the screens, help texts |
| `scripts/map_screen.gd`, `cosmos.gd` | galaxy map, painted planets and sky |
| `scripts/arena/` | the fight: layouts (`arena_map`), rules (`arena_sim`), bots (`arena_brain`), how it looks (`arena_stage`) and how you steer it (`arena_view`) |
| `scripts/battle_*.gd` | everything around the fight: shop and team page (`screen`), figures, effects, weather |
| `scripts/breed_screen.gd`, `genmod_lab.gd` | hybreeding, fusion lab |
| `scripts/orders.gd`, `orders_board.gd` | orders, ration card, wanted animals, programme |
| `scripts/online/radio.gd`, `friends_screen.gd` | friends: what goes to the server and comes back, the page for it |
| `server/` | the small server for friends (Cloudflare); **`server/README.md` says how to put everything online** |
| `site/`, `export/`, `.github/workflows/publish.yml` | the website, what is added to the download, and what builds and publishes both |
| `scripts/snd.gd`, `audio/` | music and sounds |
| `scripts/shutter.gd` | the steel doors between two pages |
| `scripts/retro.gd`, `ui.gd`, `icons.gd` | the look of panels, buttons and symbols |
| `scripts/ship/` | your ship, its hall, the stage of a single creature, the hatching |
| `scripts/creatures/` | the fighting creatures: species, bodies, movement |
| `scripts/explore/explore_screen.gd` | everything on a planet: tools, riding, disasters, interface |
| `scripts/explore/pilot.gd`, `cockpit.gd`, `capsule.gd` | getting in and out, flying, the cabin, the hull |
| `scripts/explore/explorer.gd`, `suit.gd` | you and your space suit |
| `scripts/explore/biomes.gd` | what grows, lives and lies on every planet |
| `scripts/explore/sphere_world.gd`, `sphere_terrain.gd` | the round planets |
| `scripts/explore/disasters.gd`, `weather.gd` | disasters and weather |
| `scripts/explore/wildlife.gd`, `fauna.gd` | how animals behave, how they are built and move |
| `scripts/explore/films.gd`, `loading_screen.gd`, `art/film/` | the films of landing and leaving |
| `scripts/prologue.gd` | the prologue, and the epilogue once the Sun is free |
| `scripts/explore/baked.gd`, `art/planets/`, `art/animals.res`, `art/fungi/` | worked out once and kept: far ground, homes of the animals, their photos, the mushrooms |
| `scripts/creatures/crew_film.gd`, `crew_baker.gd`, `fight_double.gd`, `art/crew/` | the creatures as films: hall, cards, turntable, and every movement of a battle from all sides; a new hybrid is filmed while you look at the map or stand in the hall |
| `scripts/commission.gd`, `scripts/explore/programs.gd`, `shader_store.gd`, `program_list.gd` | the graphics programs: prepared once, short loading, no stutter while you play |
| `scripts/explore/art_list.gd`, `geo.gd` | what a planet needs is read as soon as you choose it on the map |

`versions/` holds older versions and update packages; Godot ignores it. The log of the last game is in
Godot under *Project > Open User Data Folder*, `logs/godot.log`.

Sources of sounds and fonts: `CREDITS.txt`.
