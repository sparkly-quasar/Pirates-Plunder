class_name ServerLobbyBox
extends VBoxContainer

## Online, before setting sail: every crew and who sails it, as the server (or
## the host) describes it (Net.lobby), a button to move to any crew nobody
## sails yet or the computer would sail, and for the player who leads a
## server game a Set Sail button, which gives the seats nobody has taken to
## the computer. Used by the setup screen and, rejoining a saved match, by
## the server list.

## Whether this player has chosen their crew (only then may the leader sail).
var chosen := false:
	set(value):
		chosen = value
		_refresh()

var _seats: RichTextLabel
var _sail: Button
var _switch_row: HFlowContainer
var _asked := false
var _moving := false # asked to move to another crew; waiting for the answer

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	_seats = RichTextLabel.new()
	_seats.bbcode_enabled = true
	_seats.fit_content = true
	_seats.scroll_active = false
	_seats.custom_minimum_size = Vector2(560, 0)
	_seats.add_theme_font_size_override("normal_font_size", 15)
	add_child(_seats)
	_switch_row = HFlowContainer.new()
	_switch_row.add_theme_constant_override("h_separation", 8)
	_switch_row.add_theme_constant_override("v_separation", 6)
	add_child(_switch_row)
	_sail = Button.new()
	_sail.custom_minimum_size = Vector2(0, 40)
	_sail.add_theme_font_size_override("font_size", 17)
	_sail.pressed.connect(_on_sail)
	add_child(_sail)
	Net.lobby_changed.connect(_on_lobby_changed)
	_refresh()

## A method, not a lambda, so Godot disconnects it from the autoload when this
## box goes. A change (someone joining as we asked, say) re-offers the button.
func _on_lobby_changed() -> void:
	_asked = false
	_moving = false
	_refresh()

func _refresh() -> void:
	if _seats == null:
		return
	var lobby := Net.lobby
	visible = not lobby.is_empty()
	if not visible:
		return
	var leader := int(lobby.get("leader", -1))
	var lines: Array[String] = []
	var choosing := false
	var open := 0
	for seat in lobby.get("seats", []):
		if not seat is Dictionary:
			continue
		var t := clampi(int(seat.get("team", 0)), 0, GameConfig.MAX_TEAMS - 1)
		var state := ""
		match str(seat.get("who", "")):
			"computer":
				state = "the computer"
			"open":
				state = "waiting for a player..."
				open += 1
			"host":
				state = GameConfig.clean_name(str(seat.get("name", ""))) + ", hosting"
			_:
				var who := GameConfig.clean_name(str(seat.get("name", "")))
				if who == "":
					who = "a player"
				if bool(seat.get("captain", false)):
					who = "[color=#ffcc33]Captain[/color] " + who
				if t == GameConfig.my_team:
					who += " (you)"
				var ready := bool(seat.get("ready", false))
				choosing = choosing or not ready
				state = who + (", ready" if ready else ", choosing a crew...")
				if t == leader:
					state += "   [color=#ffdd8c]leads the game[/color]"
		lines.append("[color=#%s]%s[/color]   %s" % [Character.ui_colour(t).to_html(false), GameConfig.team_name(t), state])
	_seats.text = "\n".join(lines)
	_build_switches(lobby)
	_sail.visible = Net.i_lead() and not bool(lobby.get("auto", false))
	if _asked:
		return
	_sail.disabled = not chosen or choosing
	if not chosen:
		_sail.text = "Set Sail (once you've chosen your crew)"
	elif choosing:
		_sail.text = "Set Sail (once everyone here has chosen a crew)"
	elif open > 0:
		_sail.text = "Set Sail Now: the computer sails the %d open crew%s" % [open, "" if open == 1 else "s"]
	else:
		_sail.text = "Set Sail"

## A button for each crew we could move to.
func _build_switches(lobby: Dictionary) -> void:
	for c in _switch_row.get_children():
		_switch_row.remove_child(c)
		c.queue_free()
	if not bool(lobby.get("switch", false)):
		return
	for seat in lobby.get("seats", []):
		if not seat is Dictionary:
			continue
		var t := clampi(int(seat.get("team", 0)), 0, GameConfig.MAX_TEAMS - 1)
		var who := str(seat.get("who", ""))
		if t == GameConfig.my_team or not who in ["open", "computer"]:
			continue
		var b := Button.new()
		b.name = "Sail%d" % t
		b.text = "Sail the %s instead" % GameConfig.team_name(t)
		b.tooltip_text = "Take this crew%s." % (": the computer sails yours" if who == "computer" else "")
		b.add_theme_color_override("font_color", Character.ui_colour(t))
		b.custom_minimum_size = Vector2(0, 36)
		b.disabled = _moving
		b.pressed.connect(func() -> void:
			_moving = true
			for other in _switch_row.get_children():
				(other as Button).disabled = true
			Net.request_seat(t))
		_switch_row.add_child(b)

func _on_sail() -> void:
	_asked = true
	_sail.disabled = true
	_sail.text = "Setting sail..."
	Net.request_sail()
