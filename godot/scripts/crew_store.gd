extends RefCounted

## A dedicated server keeps players' crews, so one trained on a computer can
## be fetched on a phone or another computer (Play on a Server > Your Crew).
## Each is kept under the player's crew code (GameConfig.crew_code()), with
## their campaign progress: what GameConfig.crew_bundle() makes.
##
## One file per crew in the crews folder, named by a hash of the code, so the
## folder never shows anyone's code. A crew is checked (GameConfig.clean_bundle)
## both here and on the device that fetches it. Kept small: at most KEEP_MOST
## crews (the ones untouched longest go first), none older than `days`.
##
## Not a class_name, like the server's own scripts. Load it by path.

const KEEP_MOST := 500
## The most a crew may weigh when it arrives (var_to_bytes); a full crew of 64
## with records is well under this.
const MAX_BYTES := 48000

var folder := ""
var days := 365.0
var _at := {}               # file key -> when it was last saved or fetched (Unix time)

func open(path: String, keep_days: float) -> Error:
	folder = path
	days = keep_days
	var where := ProjectSettings.globalize_path(folder)
	var err := DirAccess.make_dir_recursive_absolute(where)
	if err != OK and not DirAccess.dir_exists_absolute(where):
		folder = ""
		return err
	var probe := where.path_join(".write-test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		folder = ""
		return ERR_FILE_CANT_WRITE
	f.close()
	DirAccess.remove_absolute(probe)
	_scan()
	prune()
	return OK

func enabled() -> bool:
	return folder != ""

func count() -> int:
	return _at.size()

## The file a code's crew lives in: a hash, never the code itself.
static func key_of(code: String) -> String:
	return ("pirates-plunder-crew:" + code).sha256_text().left(32)

func _path(key: String) -> String:
	return folder.path_join(key + ".cfg")

func _scan() -> void:
	_at.clear()
	var dir := DirAccess.open(ProjectSettings.globalize_path(folder))
	if dir == null:
		return
	for f in dir.get_files():
		if not f.ends_with(".cfg"):
			continue
		var cfg := ConfigFile.new()
		if cfg.load(_path(f.get_basename())) == OK:
			_at[f.get_basename()] = float(cfg.get_value("kept", "touched", cfg.get_value("kept", "at", 0.0)))

## Saves `raw` (a crew bundle) under `code`, in place of whatever was there.
## Returns {} when kept, else {"why": ...}. `who` is the player's name, shown
## later as who saved it.
func put(code: String, raw: Variant, who: String, now: float) -> Dictionary:
	if not enabled():
		return {"why": "This server doesn't keep crews."}
	if var_to_bytes(raw).size() > MAX_BYTES:
		return {"why": "That crew is too big to keep here."}
	var bundle := GameConfig.clean_bundle(raw)
	if GameConfig.bundle_empty(bundle):
		return {"why": "There's nothing in that crew to keep yet."}
	var key := key_of(code)
	var cfg := ConfigFile.new()
	cfg.set_value("kept", "crew", bundle.crew)
	cfg.set_value("kept", "campaign", bundle.campaign)
	cfg.set_value("kept", "at", now)
	cfg.set_value("kept", "touched", now)
	cfg.set_value("kept", "by", GameConfig.clean_name(who))
	if cfg.save(_path(key)) != OK:
		return {"why": "The server couldn't save it (its disk may be full)."}
	_at[key] = now
	prune(now)
	return {}

## The crew kept under `code`: {"crew", "campaign", "at", "by"}, or {} if none.
func fetch(code: String, now: float) -> Dictionary:
	if not enabled():
		return {}
	var key := key_of(code)
	if not _at.has(key):
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(_path(key)) != OK:
		_at.erase(key)
		return {}
	var out := GameConfig.clean_bundle({"crew": cfg.get_value("kept", "crew", []), "campaign": cfg.get_value("kept", "campaign", {})})
	out["at"] = float(cfg.get_value("kept", "at", 0.0))
	out["by"] = GameConfig.clean_name(str(cfg.get_value("kept", "by", "")))
	# Looked at counts as used: kept a full `days` from now.
	cfg.set_value("kept", "touched", now)
	cfg.save(_path(key))
	_at[key] = now
	return out

## Lets go of crews untouched for `days`, then the longest untouched until at
## most KEEP_MOST are left.
func prune(now := -1.0) -> void:
	if not enabled():
		return
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var keys := _at.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(_at[a]) > float(_at[b]))
	for i in keys.size():
		var key: String = keys[i]
		if i >= KEEP_MOST or (days > 0.0 and now - float(_at[key]) > days * 86400.0):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(key)))
			_at.erase(key)
