extends Node
# Your Crew on a server, between devices, against the real server
# (tools/crew_test.sh starts it, then these one after another, each with
# its own files, as if on its own device). Not shipped.
#
#   crew-ann     a computer with a trained crew and two campaign islands won:
#                signs in with a name and password, finds nothing kept, and
#                keeps its crew on the server.
#   crew-phone   a fresh device: the same name and password, finds that crew,
#                and brings it here (crew and campaign progress).
#   crew-old     posing as 0.0.1: still finds the crew (versions don't matter
#                for crews), and nothing is downloaded or seated.
#   crew-cheat   an edited crew (a Runner with sword 99) under another code:
#                the server keeps it within the coaching caps.

const ADDRESS := "127.0.0.1:24671"
const NAME := "Ann"
const PASSWORD := "treasure1"

var role := "crew-ann"
var failures := 0
var browser: Control

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("  [FAIL] %s timed out" % role)
		_finish())
	# This "device's" own files, empty to start with.
	GameConfig.player_path = "user://crew_test_%s_player.cfg" % role
	GameConfig.crew_path = "user://crew_test_%s_crew.cfg" % role
	GameConfig.crew_backup_path = "user://crew_test_%s_backup.cfg" % role
	Campaign.path = "user://crew_test_%s_campaign.cfg" % role
	for p in [GameConfig.player_path, GameConfig.crew_path, GameConfig.crew_backup_path, Campaign.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	GameConfig.load_crew()
	Campaign.reset(true)
	Net.updater.dry_run = true
	if role == "crew-ann":
		var scout := CharacterStats.make(CharacterStats.Kind.SCOUT, "Hawkeye")
		scout.vision = 100.0
		GameConfig.crew = [scout.to_dict(), CharacterStats.make(CharacterStats.Kind.DIGGER, "Mole").to_dict(),
			CharacterStats.make(CharacterStats.Kind.SWORDSMAN, "Blade").to_dict()]
		GameConfig.save_crew()
		Campaign.win(0)
		Campaign.win(1)
	elif role == "crew-cheat":
		var runner := CharacterStats.make(CharacterStats.Kind.RUNNER, "Cheat").to_dict()
		runner.swordfighting = 99.0
		GameConfig.crew = [runner]
	browser = load("res://scenes/ServerBrowser.tscn").instantiate()
	browser.set("scan_tailnet", false)
	get_tree().root.add_child(browser)
	await get_tree().process_frame
	browser.address_edit.text = ADDRESS
	browser.call("_look_up")
	_check(await _until(func() -> bool: return not browser.finder.servers().is_empty()), "%s: the server list finds the test server" % role)
	_check(bool(browser.finder.servers()[0].get("keep", false)), "%s: it says it keeps crews" % role)
	await _until(func() -> bool: return browser.find_child("YourCrew", true, false) != null)
	_press("YourCrew")
	_check(await _until(func() -> bool: return browser.get("_crew_known")), "%s: Your Crew asks the server what it keeps" % role)
	if role == "crew-cheat":
		await _cheat()
	else:
		_sign_in()
		_check(await _until(func() -> bool: return browser.get("_crew_known") and not browser.get("_busy")), "%s: asks again under the name and password's code" % role)
		match role:
			"crew-ann":
				await _ann()
			"crew-phone":
				await _phone()
			_:
				await _old()
	_finish()

func _sign_in() -> void:
	(_find("CrewName") as LineEdit).text = NAME
	(_find("CrewPassword") as LineEdit).text = PASSWORD
	_press("UseLogin")

func _ann() -> void:
	_check(GameConfig.crew_code() == GameConfig.code_for(NAME, PASSWORD), "crew-ann: uses the name and password's code")
	_check((browser.get("_crew_kept") as Dictionary).is_empty(), "crew-ann: nothing is kept under it yet")
	_press("KeepHere")
	_check(await _until(func() -> bool: return str(browser.get("_crew_note")).begins_with("Kept.")), "crew-ann: Keep This Device's Crew Here: %s" % browser.get("_crew_note"))
	var kept: Dictionary = browser.get("_crew_kept")
	_check(browser.same_crew(kept, GameConfig.crew_bundle()) and kept.crew.size() == 3 and kept.campaign.won[0].size() == 2,
		"crew-ann: the server now keeps this device's crew and progress")
	_check(Net.role == Net.Role.NONE, "crew-ann: and the connection was let go")

func _phone() -> void:
	var kept: Dictionary = browser.get("_crew_kept")
	_check(kept.get("crew", []).size() == 3 and str(kept.get("by", "")) != "", "crew-phone: finds the crew kept from the other device (%s)" % GameConfig.bundle_summary(kept))
	_press("BringHere") # nothing trained here: no second click needed
	await get_tree().process_frame
	var names := GameConfig.crew.map(func(d: Dictionary) -> String: return str(d.name))
	_check(names == ["Hawkeye", "Mole", "Blade"] and float(GameConfig.crew[0].vision) == 100.0 and Campaign.won_count() == 2,
		"crew-phone: the crew, coaching and campaign are on this device now (%s, %d islands)" % [str(names), Campaign.won_count()])
	var cfg := ConfigFile.new()
	_check(cfg.load(GameConfig.crew_path) == OK and cfg.get_value("crew", "people", []).size() == 3, "crew-phone: and saved on this device")

func _old() -> void:
	_check(GameConfig.version() == "0.0.1", "crew-old: posing as version 0.0.1")
	_check((browser.get("_crew_kept") as Dictionary).get("crew", []).size() == 3, "crew-old: an older copy still finds the kept crew")
	_check(not browser.update_label.visible and not Net.updater.is_downloading(), "crew-old: nothing downloaded or offered for a crew errand")

func _cheat() -> void:
	_press("KeepHere")
	_check(await _until(func() -> bool: return str(browser.get("_crew_note")).begins_with("Kept.")), "crew-cheat: kept: %s" % browser.get("_crew_note"))
	var kept: Dictionary = browser.get("_crew_kept")
	_check(kept.crew.size() == 1 and float(kept.crew[0].swordfighting) == 40.0,
		"crew-cheat: an edited Runner's sword is kept at the coaching cap, 40 (%s)" % str(kept.crew[0].swordfighting if not kept.crew.is_empty() else "none"))

func _until(cond: Callable, seconds := 12.0) -> bool:
	var waited := 0.0
	while not cond.call() and waited < seconds:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return cond.call()

## The panel rebuilds itself after each answer: the control by that name that
## isn't on its way out.
func _find(node_name: String) -> Control:
	for n in browser.find_children(node_name, "Control", true, false):
		if not n.is_queued_for_deletion():
			return n
	return null

func _press(node_name: String) -> void:
	var b := _find(node_name) as Button
	if b == null or b.disabled:
		_check(false, "%s: no button %s to press" % [role, node_name])
		return
	b.pressed.emit()

func _check(ok: bool, what: String) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		failures += 1

func _finish() -> void:
	print("NET_RESULT %s %s" % [role, "PASS" if failures == 0 else "FAIL"])
	Net.leave()
	for p in [GameConfig.player_path, GameConfig.crew_path, GameConfig.crew_backup_path, Campaign.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().quit(0 if failures == 0 else 1)
