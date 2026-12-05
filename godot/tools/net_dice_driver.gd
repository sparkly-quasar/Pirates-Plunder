extends Node
# Choosing your crew and the dice roll for who moves first, against the real
# server (tools/dice_test.sh starts it, with the dice on, and these two).
# Not shipped.
#
#   dice-a  Alice: starts a game of 3 crews, 2 for players (the Corsairs are
#           the computer's), sails the NAVS and chooses her crew. Sees Bob
#           move to the Corsairs and the computer take the Pirates. In the
#           game, rolls her die from the dice panel; the computer rolls for
#           the Pirates; whoever rolled highest moves first.
#   dice-b  Bob: joins as the Pirates, asks for the Corsairs instead (the
#           computer's crew), gets them, chooses his crew; the game sets sail
#           by itself (every player seat taken), and he rolls his die too.

const ADDRESS := "127.0.0.1:24665"

var role := "dice-a"
var failures := 0

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void:
		print("  [FAIL] %s timed out" % role)
		_finish())
	GameConfig.reset()
	GameConfig.mode = GameConfig.Mode.GUEST
	if role == "dice-a":
		_check(Net.join_game(ADDRESS) == OK, "alice: connecting")
		Net.server_request = {"crews": 3, "seats": 2, "length": 0, "size": 3}
		await Net.joined
		_check(GameConfig.my_team == 0, "alice: starts the game and sails the NAVS")
		await _until(func() -> bool: return not Net.lobby.is_empty())
		Net.send_ready(GameConfig.editing_counts())
		await _until(func() -> bool: return _seat(2).get("who", "") == "player", 40.0)
		_check(_seat(1).get("who", "") == "computer" and str(_seat(2).get("name", "")) == "Bob",
			"alice: Bob moved to the Corsairs, and the computer sails the Pirates now")
	else:
		var finder := ServerFinder.new()
		add_child(finder)
		var waited_for := 0.0
		while waited_for < 40.0:
			finder.look_up(ADDRESS)
			var s: Dictionary = await finder.found
			if s.state == "setup":
				break
			await get_tree().create_timer(0.5).timeout
			waited_for += 0.5
		_check(Net.join_game(ADDRESS) == OK, "bob: connecting")
		Net.server_request = null
		await Net.joined
		_check(GameConfig.my_team == 1, "bob: joins as the Pirates")
		await _until(func() -> bool: return bool(Net.lobby.get("switch", false)))
		_check(_seat(2).get("who", "") == "computer", "bob: the lobby offers the computer's Corsairs")
		var box := ServerLobbyBox.new()
		add_child(box)
		await get_tree().process_frame
		var take: Button = box.find_child("Sail2", true, false)
		_check(take != null and take.text == "Sail the Corsairs instead", "bob: with a button to sail them instead")
		if take != null:
			take.pressed.emit()
		await Net.seat_changed
		_check(GameConfig.my_team == 2 and GameConfig.is_friend(2) and GameConfig.is_computer(1),
			"bob: he sails the Corsairs now, and the computer the Pirates")
		box.queue_free()
		Net.send_ready(GameConfig.editing_counts())
	await _until(func() -> bool: return Net.game_server != null and Net.game_server.started, 60.0)
	var g: GameServer = Net.game_server
	var F := GameConfig.Ctrl.FRIEND
	var C := GameConfig.Ctrl.COMPUTER
	_check(g.ctrl == [F, C, F], "%s: in the game: NAVS and Corsairs players, the Pirates the computer's (%s)" % [role, str(g.ctrl)])
	await _until(func() -> bool: return g.rolling, 20.0)
	var me := GameConfig.my_team
	_check(g.rolling and g.roll_wait.has(me), "%s: the game opens with the dice roll, ours still to roll" % role)
	var panel: Node = get_tree().root.find_child("DicePanel", true, false)
	var button: Button = panel.find_child("Roll%d" % me, true, false) if panel != null else null
	_check(panel != null and (panel as Control).visible and button != null and button.visible
		and not (panel.find_child("Roll%d" % (2 if me == 0 else 0), true, false) as Button).visible,
		"%s: the dice panel shows, with a Roll button for our crew only" % role)
	_check(not g._can_act(me), "%s: no orders until it's rolled" % role)
	await get_tree().create_timer(0.5).timeout
	if button != null:
		button.pressed.emit()
	await _until(func() -> bool: return g.rolls.has(me), 10.0)
	_check(int(g.rolls.get(me, 0)) >= 1 and int(g.rolls.get(me, 0)) <= 6, "%s: our die rolled a %d" % [role, int(g.rolls.get(me, 0))])
	# Ties roll again: keep clicking while ours is asked for.
	var waited := 0.0
	while g.rolling and waited < 40.0:
		if g.roll_wait.has(me) and button != null and button.visible:
			button.pressed.emit()
		await get_tree().create_timer(0.3).timeout
		waited += 0.3
	_check(not g.rolling, "%s: the roll is settled and the game begins" % role)
	var best := -1
	for t in g.rolls:
		if best < 0 or int(g.rolls[t]) > int(g.rolls[best]):
			best = t
	_check(g.rolls.has(1), "%s: the computer rolled for the Pirates" % role)
	_check(g.first_team == best and g.current_team == best,
		"%s: the %s rolled highest (%s) and move first" % [role, GameServer.TEAM_NAMES[best], str(g.rolls)])
	await get_tree().create_timer(1.0).timeout
	_finish()

func _seat(team: int) -> Dictionary:
	for seat in Net.lobby.get("seats", []):
		if int(seat.team) == team:
			return seat
	return {}

func _until(cond: Callable, limit := 20.0) -> void:
	var waited := 0.0
	while not cond.call():
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited > limit:
			print("  [FAIL] %s waited too long" % role)
			_finish()
			return

func _check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
	print(("  [PASS] " if cond else "  [FAIL] "), label)

func _finish() -> void:
	print("NET_RESULT %s: %s" % [role, "ALL PASS" if failures == 0 else "FAIL"])
	Net.leave_and_quit(0 if failures == 0 else 1)
