class_name DicePanel
extends PanelContainer

## Who moves first, at the start of a multiplayer game (GameServer.start_roll):
## a die for every crew, a Roll button on the ones this screen's players sail,
## and what came of it. The die tumbles for a moment before it shows the roll
## the game made (on the host or server, so nobody can load the dice).

const TUMBLE := 0.6 ## seconds a die tumbles before it lands

var server: GameServer
var _rows := {}       # crew -> {die: Die, button: Button, label: Label}
var _shown := {}      # crew -> the roll its die shows (or is tumbling to)
var _text: Label

func setup(s: GameServer) -> void:
	server = s
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.05, 0.94)
	style.border_color = Color(0.85, 0.70, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(440, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "WHO MOVES FIRST?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.87, 0.55))
	box.add_child(title)
	var how := Label.new()
	how.text = "Every crew rolls a die. The highest roll moves first."
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.add_theme_font_size_override("font_size", 14)
	how.modulate = Color(1, 1, 1, 0.75)
	box.add_child(how)
	for t in server.team_count:
		if server.characters.filter(func(c: Character) -> bool: return c.team == t).is_empty():
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var name := Label.new()
		name.text = GameServer.TEAM_NAMES[t]
		name.custom_minimum_size = Vector2(130, 0)
		name.add_theme_font_size_override("font_size", 18)
		name.add_theme_color_override("font_color", Character.ui_colour(t))
		row.add_child(name)
		var die := Die.new()
		die.custom_minimum_size = Vector2(52, 52)
		row.add_child(die)
		var b := Button.new()
		b.name = "Roll%d" % t
		b.text = "Roll"
		b.custom_minimum_size = Vector2(110, 44 if Touch.enabled else 36)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: server.intent(t, "roll"))
		row.add_child(b)
		var note := Label.new()
		note.custom_minimum_size = Vector2(120, 0)
		note.add_theme_font_size_override("font_size", 14)
		row.add_child(note)
		box.add_child(row)
		_rows[t] = {"die": die, "button": b, "label": note}
	_text = Label.new()
	_text.name = "RollText"
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 18)
	_text.add_theme_color_override("font_color", Color(1.0, 0.87, 0.55))
	box.add_child(_text)
	server.dice_changed.connect(refresh)
	refresh()

func refresh() -> void:
	visible = server.rolling
	if not visible:
		return
	for t in _rows:
		var row: Dictionary = _rows[t]
		var waiting := server.roll_wait.has(t)
		var mine := server.is_local_team(t) and server.is_person(t)
		var b: Button = row.button
		b.visible = waiting and mine
		b.disabled = not server.started or server.paused
		var note: Label = row.label
		if waiting and not mine:
			note.text = "the computer..." if server.is_computer(t) else "rolling..."
		else:
			note.text = ""
		var value := int(server.rolls.get(t, 0))
		var die: Die = row.die
		die.lit = waiting
		if value != int(_shown.get(t, 0)):
			_shown[t] = value
			die.tumble_to(value, TUMBLE)
	_text.text = server.roll_text

## One die, drawn: a rounded square with pips, or a question mark before it's
## rolled. tumble_to() rolls through random faces before landing.
class Die extends Control:
	var face := 0
	var lit := false
	var _target := 0
	var _left := 0.0
	var _next := 0.0

	func tumble_to(value: int, seconds: float) -> void:
		_target = value
		if value <= 0:
			face = 0
			_left = 0.0
			queue_redraw()
			return
		_left = seconds
		_next = 0.0

	func _process(delta: float) -> void:
		if _left <= 0.0:
			return
		_left -= delta
		_next -= delta
		if _left <= 0.0:
			face = _target
			queue_redraw()
		elif _next <= 0.0:
			_next = 0.07
			face = randi_range(1, 6)
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size).grow(-2)
		var tumbling := _left > 0.0
		var body := StyleBoxFlat.new()
		body.bg_color = Color(0.96, 0.93, 0.85)
		body.set_corner_radius_all(int(r.size.x * 0.18))
		body.border_color = Color(1.0, 0.85, 0.4) if lit else Color(0.4, 0.33, 0.25)
		body.set_border_width_all(3 if lit else 2)
		var at := r
		if tumbling:
			at.position += Vector2(randf_range(-2, 2), randf_range(-2, 2))
		draw_style_box(body, at)
		if face <= 0:
			draw_string(get_theme_default_font(), at.position + Vector2(at.size.x * 0.33, at.size.y * 0.72), "?",
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(at.size.y * 0.6), Color(0.35, 0.28, 0.2))
			return
		var pips := {1: [[1, 1]], 2: [[0, 0], [2, 2]], 3: [[0, 0], [1, 1], [2, 2]], 4: [[0, 0], [2, 0], [0, 2], [2, 2]],
			5: [[0, 0], [2, 0], [1, 1], [0, 2], [2, 2]], 6: [[0, 0], [2, 0], [0, 1], [2, 1], [0, 2], [2, 2]]}
		var step := at.size / 4.0
		for p in pips[clampi(face, 1, 6)]:
			draw_circle(at.position + step * Vector2(p[0] + 1, p[1] + 1), at.size.x * 0.085, Color(0.15, 0.1, 0.08))
