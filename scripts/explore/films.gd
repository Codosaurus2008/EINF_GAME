class_name Films
extends RefCounted
## (Dec 24) The landings are films: what you see through the window was rendered in advance from the
## same world, with every setting at its highest (tools/pano.gd) - it runs smoothly whatever the
## graphics chip is doing. The cockpit round you is drawn live, so you can look around, and it moves
## exactly as in the film (state below). art/film/<planet>.ogv shows 160 x 74 degrees round the seat,
## its first picture (.webp) waits in the window while the planet is being built.
## phase = the time of day in the film (you arrive at that time). A planet without a film lands live.

const INFO := {
	"pebble": {"phase": -0.40, "sun": Vector3(-0.252, 0.865, 0.433), "sun_e": 1.525, "sun_c": Color("#f4f1fd"), "amb_c": Color("#9fa2b4"), "amb_e": 0.938, "day": 1.00, "radius": 57.60},
	"glacia": {"phase": -0.62, "sun": Vector3(-0.425, 0.765, 0.485), "sun_e": 1.100, "sun_c": Color("#d2e5fb"), "amb_c": Color("#c9dbf9"), "amb_e": 0.630, "day": 1.00, "radius": 82.80},
	"mycelia": {"phase": -0.40, "sun": Vector3(-0.252, 0.865, 0.433), "sun_e": 1.255, "sun_c": Color("#eee1ef"), "amb_c": Color("#b2a9be"), "amb_e": 1.031, "day": 0.91, "radius": 75.60},
	"aquora": {"phase": -0.40, "sun": Vector3(-0.252, 0.865, 0.433), "sun_e": 1.250, "sun_c": Color("#fef6e3"), "amb_c": Color("#c5e1fa"), "amb_e": 0.630, "day": 1.00, "radius": 90.00},
	"verdis": {"phase": -0.40, "sun": Vector3(-0.252, 0.865, 0.433), "sun_e": 1.250, "sun_c": Color("#fdf1cb"), "amb_c": Color("#d9e1d0"), "amb_e": 0.828, "day": 1.00, "radius": 86.40},
	"ferrum": {"phase": -0.50, "sun": Vector3(-0.333, 0.824, 0.458), "sun_e": 1.027, "sun_c": Color("#f6b27c"), "amb_c": Color("#bc9484"), "amb_e": 0.849, "day": 0.91, "radius": 79.20},
	"voltara": {"phase": -0.40, "sun": Vector3(-0.252, 0.865, 0.433), "sun_e": 0.549, "sun_c": Color("#c9c5f7"), "amb_c": Color("#a9a8cb"), "amb_e": 1.169, "day": 0.50, "radius": 82.80},
	"solara": {"phase": -0.58, "sun": Vector3(-0.395, 0.786, 0.476), "sun_e": 1.351, "sun_c": Color("#fdf0d1"), "amb_c": Color("#efe6d0"), "amb_e": 0.648, "day": 1.00, "radius": 75.60},
}
const T := 10.6                  # s from orbit to the ground
const TAIL := 1.7                # s after touchdown
const HIGH := 260.0              # m above the ground at the start
const YAW := 80.0                # degrees to each side ...
const DOWN := -14.0              # ... and from here ...
const UP := 60.0                 # ... to here


static var off := false          # (tests)
static func info(planet_id: String) -> Dictionary:
	if off or Game.autotest or not INFO.has(planet_id):
		return {}
	var p := "res://art/film/%s" % planet_id
	return INFO[planet_id] if ResourceLoader.exists(p + ".ogv") and ResourceLoader.exists(p + ".webp") else {}


const AWAY_FROM := 4.9           # the way up is the landing the other way round, from here on (above the clouds) ...
const AWAY_T := 4.9              # ... and lasts so long
const CLOUD := {"verdis": Color("#dee2d6"), "aquora": Color("#e2e7e7"), "glacia": Color("#d4dee6"), "mycelia": Color("#968aa8"), "ferrum": Color("#6c5446"), "voltara": Color("#5c6078"), "solara": Color("#d4bc92")}


## Is there a film of the way up into space? (Dec 25)
static func has_away(planet_id: String) -> bool:
	return not off and not Game.autotest and INFO.has(planet_id) and CLOUD.has(planet_id) and ResourceLoader.exists("res://art/film/%s_away.ogv" % planet_id)


## How the capsule moves: h = metres above the landing place, spd, heat, tilt, roll, thr (engine)
static func state(t: float, radius: float) -> Dictionary:
	var s := clampf(t / T, 0.0, 1.0)
	var h := _high(s)
	var v := (h - _high(clampf((t + 0.02) / T, 0.0, 1.0))) / 0.02
	if t >= T:
		return {"h": 0.0, "spd": 0.0, "heat": 0.0, "tilt": 0.0, "roll": 0.0, "thr": clampf(0.95 - (t - T) * 3.0, 0.0, 1.0), "s": 1.0}
	var dip := acos(clampf(radius / (radius + h + 1.1), 0.0, 1.0))
	return {"h": h, "spd": v, "s": s,
		"heat": 0.95 * smoothstep(0.10, 0.24, s) * (1.0 - smoothstep(0.34, 0.52, s)),
		"tilt": -(dip + 0.10) * smoothstep(1.0, 16.0, h),
		"roll": (sin(t * 0.9) * 0.05 + 0.10 * (1.0 - smoothstep(0.0, 0.4, s))) * smoothstep(2.0, 30.0, h),
		"thr": clampf(1.15 - h / 70.0, 0.0, 0.95) * smoothstep(0.35, 0.45, s)}


## Drifting in orbit for a moment, then falling, then braking to a soft touch
static func _high(s: float) -> float:
	var q := clampf((s - 0.06) / 0.94, 0.0, 1.0)
	return HIGH * pow(1.0 - q, 2.7) * lerpf(1.0, 0.985, smoothstep(0.0, 0.06, s))
