class_name Prefs
## The mouse and the keys as the player likes them (Esc menu). Kept in user://controls.json.
## Keys are places on the keyboard, not letters: W A S D lie in the same spot on every keyboard.

const FILE := "user://controls.json"
const ACTIONS := [
	["forward", "Forward", KEY_W], ["back", "Back", KEY_S], ["left", "Left", KEY_A], ["right", "Right", KEY_D],
	["jump", "Jump, up", KEY_SPACE], ["run", "Run", KEY_SHIFT], ["down", "Down, dive", KEY_C],
	["attack", "Attack (battle)", KEY_SPACE], ["power", "Strength (battle)", KEY_E],
]
const FIGHT := ["attack", "power"]
## (these belong to something else everywhere)
const TAKEN := [KEY_ESCAPE, KEY_TAB, KEY_BACKSPACE, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
	KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_K, KEY_G, KEY_L, KEY_J, KEY_M, KEY_META]
static var mouse := 1.0              # 1 = as it was made
static var invert := false
static var own := {}                 # action -> key, only the changed ones
static var by_hand := false          # in battles: you aim with the mouse yourself
static var learned := {}             # what you have done in a battle already: no more hints about it
static var _read := false


static func setup() -> void:
	if _read:
		return
	_read = true
	if not FileAccess.file_exists(FILE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if typeof(d) != TYPE_DICTIONARY:
		return
	var di := d as Dictionary
	mouse = clampf(float(di.get("mouse", 1.0)), 0.2, 3.0)
	invert = bool(di.get("invert", false))
	by_hand = bool(di.get("by_hand", false))
	if typeof(di.get("learned")) == TYPE_DICTIONARY:
		learned = di["learned"]
	var k: Variant = di.get("keys", {})
	if typeof(k) == TYPE_DICTIONARY:
		for a: Array in ACTIONS:
			if (k as Dictionary).has(a[0]):
				own[a[0]] = int((k as Dictionary)[a[0]])


static func save() -> void:
	if Game.autotest:
		return
	SafeFile.write(FILE, JSON.stringify({"mouse": mouse, "invert": invert, "keys": own, "by_hand": by_hand, "learned": learned}))


static func key(action: String) -> Key:
	setup()
	if own.has(action):
		return int(own[action]) as Key
	for a: Array in ACTIONS:
		if a[0] == action:
			return a[2]
	return KEY_NONE


static func held(action: String) -> bool:
	return Input.is_physical_key_pressed(key(action))


static func axis(minus: String, plus: String) -> float:
	return (1.0 if held(plus) else 0.0) - (1.0 if held(minus) else 0.0)


## What is written on that key of this keyboard
static func name_of(action: String) -> String:
	var k := key(action)
	if k in [KEY_SPACE, KEY_SHIFT, KEY_CTRL, KEY_ALT]:
		return {KEY_SPACE: "Space", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt"}[k]
	var l := DisplayServer.keyboard_get_label_from_physical(k) if DisplayServer.get_name() != "headless" else k
	return OS.get_keycode_string(l if l != KEY_NONE else k)


## Puts an action on a key. Returns "" or why that does not work. (Two actions of the same place swap.)
static func bind(action: String, k: Key) -> String:
	setup()
	if k in TAKEN or k == KEY_NONE:
		return "%s is used for something else" % OS.get_keycode_string(k)
	var fight := action in FIGHT
	var was := key(action)
	for a: Array in ACTIONS:
		var other := str(a[0])
		if other == action or key(other) != k:
			continue
		# (jump and the attack may share a key: one is for the planets, the other for the battles)
		if (other in FIGHT) != fight and (other in ["jump", "run", "down"] or action in ["jump", "run", "down"]):
			continue
		own[other] = was
	own[action] = k
	save()
	return ""


static func standard() -> void:
	own.clear()
	mouse = 1.0
	invert = false
	by_hand = false
	save()


## How far the view turns for a movement of the mouse
static func turn(rel: Vector2) -> Vector2:
	setup()
	return Vector2(rel.x, -rel.y if invert else rel.y) * mouse
