class_name SafeFile
## Saved games that cannot be lost half-way. A file is first written beside the old one, read back and
## compared, and only then takes its place; if the computer is switched off in between, one of the two is
## still whole. Before a saved game is replaced, a copy of it goes into user://backups (the last KEEP of
## them, at least APART seconds apart) - the player can go back to one of them (Esc menu, Saved games).

const DIR := "user://backups"
const KEEP := 6
const APART := 900.0
static var told := ""                # what had to be repaired while reading ("" = nothing)
static var _last := {}               # file -> when its last backup was made (s since the start of the game)


static func write(path: String, text: String, backup := false) -> bool:
	var fresh := path + ".new"
	var f := FileAccess.open(fresh, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var bad := f.get_error() != OK
	f.close()
	if bad or FileAccess.get_file_as_string(fresh) != text:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fresh))
		push_warning("could not write %s (is the disk full?)" % path)
		return false
	if backup:
		keep(path)
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(fresh), ProjectSettings.globalize_path(path)) == OK


## The contents of a file: the newest version of it that is whole. ok(data) says whether it is.
static func read(path: String, ok: Callable) -> Dictionary:
	# (a whole ".new" is younger than the file itself: it was written, but could not take its place any more)
	var all: Array = [path + ".new", path]
	for b: Dictionary in backups(path):
		all.append(b["path"])
	var broken := false
	for p: String in all:
		if not FileAccess.file_exists(p):
			continue
		var d := _parse(p)
		if not d.is_empty() and ok.call(d):
			if p == path + ".new":
				DirAccess.rename_absolute(ProjectSettings.globalize_path(p), ProjectSettings.globalize_path(path))
			elif p != path:
				told = "The saved game was damaged. The last good one (%s) was brought back." % ago(p)
				if broken:
					# (the damaged one is kept too: maybe something in it can still be read)
					DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".damaged"))
				DirAccess.copy_absolute(ProjectSettings.globalize_path(p), ProjectSettings.globalize_path(path))
			return d
		if p == path:
			broken = true
	return {}


static func _parse(p: String) -> Dictionary:
	var js := JSON.new()               # (parse_string would write an error into the log)
	if js.parse(FileAccess.get_file_as_string(p)) != OK or typeof(js.data) != TYPE_DICTIONARY:
		return {}
	return js.data


static func _stem(path: String) -> String:
	return path.get_file().get_basename()


## A copy of the file as it is now, unless there is a recent one
static func keep(path: String, at_once := false) -> void:
	if not FileAccess.file_exists(path):
		return
	var t := Time.get_ticks_msec() / 1000.0
	if not at_once and _last.has(path) and t - float(_last[path]) < APART:
		return
	if _parse(path).is_empty():          # (never push a good copy out with a damaged one)
		return
	_last[path] = t
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var to := "%s/%s-%d.json" % [DIR, _stem(path), int(Time.get_unix_time_from_system())]
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(to))
	var l := backups(path)
	for i in range(KEEP, l.size()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(l[i]["path"])))


## The copies of a file, newest first: [{"path", "time" (unix)}]
static func backups(path: String) -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	var stem := _stem(path) + "-"
	for n in d.get_files():
		if n.begins_with(stem) and n.get_extension() == "json" and n.get_basename().substr(stem.length()).is_valid_int():
			out.append({"path": "%s/%s" % [DIR, n], "time": float(n.get_basename().substr(stem.length()).to_int())})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time"]) > float(b["time"]))
	return out


static func ago(p: String) -> String:
	var s := Time.get_unix_time_from_system() - float(FileAccess.get_modified_time(p))
	return span(s)


static func span(s: float) -> String:
	if s < 90.0:
		return "a moment ago"
	if s < 5400.0:
		return "%d minutes ago" % int(round(s / 60.0))
	if s < 129600.0:
		return "%d hours ago" % int(round(s / 3600.0))
	return "%d days ago" % int(round(s / 86400.0))


## The file and everything that was kept of it
static func erase(path: String) -> void:
	for p: String in [path, path + ".new", path + ".damaged"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	for b: Dictionary in backups(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(b["path"])))
