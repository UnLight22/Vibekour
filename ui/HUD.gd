extends CanvasLayer
## HUD w stylu movement-FPS. Tylko czyta dane z gracza, nie liczy ruchu.

const SpeedLines := preload("res://ui/SpeedLines.gd")

const STATES: Array[StringName] = [&"WALK", &"SPRINT", &"CROUCH", &"SLIDE", &"AIRBORNE"]
const WHITE := Color(0.94, 0.96, 0.98)
const DIM := Color(0.94, 0.96, 0.98, 0.62)
const ACCENT := Color(0.36, 0.86, 1.0)
const AMBER := Color(1.0, 0.69, 0.15)
const SHADOW := Color(0.02, 0.03, 0.05, 0.65)
const SEGMENTS := 36
const PANEL_SIZE := Vector2(400, 190)
const MAX_POPUPS := 4

## Jeśli puste, HUD szuka węzła z grupy "player".
@export var player_path: NodePath
## Skala całego HUD-u.
@export_range(0.5, 2.0, 0.05) var ui_scale: float = 1.0
@export var bar_max_speed: float = 30.0
@export var display_smoothing: float = 25.0
@export var speed_colors: Gradient

@export_group("Powiadomienia")
@export var notification_duration: float = 1.4
## Minimalny odstęp między dwoma takimi samymi powiadomieniami.
@export var notification_cooldown: float = 0.6
## Lądowania wolniejsze niż to nie są zgłaszane (m/s w pionie).
@export var landing_min_impact: float = 4.0

@export_group("Speed lines")
@export var speed_lines_enabled: bool = true
@export var speed_lines_min_speed: float = 10.0
@export var speed_lines_full_speed: float = 24.0
@export_range(0.0, 1.5, 0.05) var speed_lines_max_intensity: float = 1.0
@export_range(0.0, 1.0, 0.01) var speed_lines_opacity: float = 0.32

var _player: Node
var _lines: SpeedLines
var _panel: Control
var _popups: Control
var _rows: VBoxContainer
var _font: FontVariation
var _small_font: FontVariation
var _shade: GradientTexture2D

# Dane wyświetlane.
var _has_player := false
var _shown_speed := 0.0
var _speed_tenths := 0
var _vertical_tenths := 0
var _peak := 0.0
var _peak_timer := 0.0
var _peak_tenths := 0
var _mode: StringName = &""
var _marker_x := -1.0
var _marker_width := 0.0
var _flash := 0.0

# Powiadomienia: najnowsze na początku.
var _notes: Array[Dictionary] = []
var _last_shown: Dictionary = {}
var _clock := 0.0
var _mode_time := 0.0
var _announced: StringName = &""
var _ground_mode: StringName = &"WALK"


func _ready() -> void:
	if speed_colors == null:
		speed_colors = Gradient.new()
		# Krótkie przejścia, żeby cyjan i bursztyn nie mieszały się w oliwkowy.
		speed_colors.offsets = PackedFloat32Array([0.0, 0.32, 0.4, 0.68, 0.72])
		speed_colors.colors = PackedColorArray([WHITE, WHITE, ACCENT, ACCENT, AMBER])
	_font = _make_font(0.7, 0.16, 0)
	_small_font = _make_font(0.35, 0.0, 2)

	# Miękkie przyciemnienie w rogu zamiast panelu: bez krawędzi i ramek.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(SHADOW, 0.6), Color(SHADOW, 0.4), Color(SHADOW, 0.0)])
	_shade = GradientTexture2D.new()
	_shade.gradient = fade
	_shade.fill = GradientTexture2D.FILL_RADIAL
	_shade.fill_from = Vector2(0, 1)
	_shade.fill_to = Vector2(1, 1)

	_lines = SpeedLines.new()
	add_child(_lines)

	_panel = _make_canvas(_draw_panel)
	_popups = _make_canvas(_draw_popups)

	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.position = Vector2(0, PANEL_SIZE.y + 4)
	_rows.resized.connect(_layout)
	_panel.add_child(_rows)

	get_viewport().size_changed.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	_clock += delta
	_update_notes(delta)

	if not is_instance_valid(_player):
		_find_player()
		if not is_instance_valid(_player):
			if _has_player:
				_has_player = false
				_mode = &""
				_panel.queue_redraw()
			_lines.update_effect(delta, 0.0, false)
			return

	var speed: float = _player.get_horizontal_speed()
	var mode: StringName = _player.get_movement_mode()
		# Tryby ścienne w panelu pokazujemy jako AIRBORNE (nie mają własnej etykiety).
	if mode == &"WALL_CLIMB" or mode == &"WALL_REBOUND":
		mode = &"AIRBORNE"
	if mode == &"ROLL":
		mode = &"CROUCH"
	var dirty := false

	_shown_speed = lerpf(_shown_speed, speed, 1.0 - exp(-display_smoothing * delta))
	if absf(_shown_speed - speed) < 0.05:
		_shown_speed = speed

	_peak_timer -= delta
	if speed >= _peak or _peak_timer <= 0.0:
		_peak = speed
		_peak_timer = 3.0

	var values := [roundi(_shown_speed * 10.0), roundi((_player.velocity as Vector3).y * 10.0),
			roundi(_peak * 10.0)]
	if values[0] != _speed_tenths or values[1] != _vertical_tenths or values[2] != _peak_tenths:
		_speed_tenths = values[0]
		_vertical_tenths = values[1]
		_peak_tenths = values[2]
		dirty = true

	if mode != _mode:
		_mode = mode
		_mode_time = 0.0
		dirty = true
	_mode_time += delta
	_announce_mode()

	# Podkreślenie płynnie przesuwa się pod aktywny stan.
	var marker := _state_rect(_mode)
	if marker.size.x > 0.0 and not is_equal_approx(_marker_x, marker.position.x):
		var blend := 1.0 if _marker_x < 0.0 else 1.0 - exp(-22.0 * delta)
		_marker_x = lerpf(_marker_x, marker.position.x, blend)
		_marker_width = lerpf(_marker_width, marker.size.x, blend)
		if absf(_marker_x - marker.position.x) < 0.3:
			_marker_x = marker.position.x
			_marker_width = marker.size.x
		dirty = true

	if _flash > 0.0:
		_flash = maxf(_flash - delta * 2.5, 0.0)
		dirty = true

	if dirty:
		_panel.queue_redraw()

	_lines.minimum_speed = speed_lines_min_speed
	_lines.full_speed = speed_lines_full_speed
	_lines.max_intensity = speed_lines_max_intensity if speed_lines_enabled else 0.0
	_lines.opacity = speed_lines_opacity
	_lines.update_effect(delta, speed, mode == &"SLIDE")


## Dodaje wiersz na przyszłe wskaźniki (wysokość, gaz, liny...).
func add_info_row() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", _small_font)
	label.add_theme_font_size_override(&"font_size", 14)
	label.add_theme_color_override(&"font_color", WHITE)
	label.add_theme_color_override(&"font_outline_color", SHADOW)
	label.add_theme_constant_override(&"outline_size", 4)
	_rows.add_child(label)
	return label


## Powiadomienie "+ TEKST". Można wywoływać także z przyszłych systemów (np. ODM).
func notify(id: StringName, detail := "", strong := false) -> void:
	if _clock - float(_last_shown.get(id, -100.0)) < notification_cooldown:
		return
	_last_shown[id] = _clock
	_notes.push_front({"text": "+ " + String(id), "detail": detail, "strong": strong,
			"age": 0.0, "y": -1.0})
	if _notes.size() > MAX_POPUPS:
		_notes.pop_back()


# --- Gracz i zdarzenia ---------------------------------------------------------

func _find_player() -> void:
	var candidate := get_node_or_null(player_path)
	if candidate == null:
		candidate = get_tree().get_first_node_in_group(&"player")
	if candidate == null or not candidate.has_method(&"get_horizontal_speed"):
		return
	_player = candidate
	_has_player = true
	if not _player.edge_boosted.is_connected(_on_edge_boosted):
		_player.edge_boosted.connect(_on_edge_boosted)
		_player.landed.connect(_on_landed)
		_player.wall_climb_started.connect(_on_wall_climb_started)
		_player.wall_rebounded.connect(_on_wall_rebounded)
		_player.rolled.connect(func(_impact: float) -> void: notify(&"ROLL"))
	_announced = _player.get_movement_mode()
	_clock = 0.0
	_last_shown.clear()
	_panel.queue_redraw()


## Powiadamia tylko o wejściu w nowy stan.
func _announce_mode() -> void:
	if _mode == _announced:
		return
	# Krótkie "mignięcia" (nierówności, krawędzie) nie są zgłaszane.
	var needed := 0.0 if _mode == &"SLIDE" else 0.12
	if _mode_time < needed:
		return
	_announced = _mode
	var past_start := _clock > 1.0 # bez komunikatów o spadaniu przy starcie
	if past_start:
		match _mode:
			&"SLIDE":
				notify(&"SLIDE")
			&"AIRBORNE":
				notify(&"AIRBORNE")
			&"SPRINT":
				# Skok w trakcie sprintu i lądowanie to nie nowy sprint.
				if _ground_mode != &"SPRINT":
					notify(&"SPRINT")
	if _mode != &"AIRBORNE":
		_ground_mode = _mode


func _on_edge_boosted(amount: float) -> void:
	notify(&"EDGE BOOST", "+%.1f M/S" % amount, true)
	_lines.boost_pulse()
	_flash = 1.0
	
func _on_wall_rebounded(strength: float) -> void:
	_last_shown.erase(&"WALL REBOUND") # każde odbicie w łańcuchu ma swój popup
	notify(&"WALL REBOUND", "+%.1f M/S" % strength, true)
	_lines.boost_pulse()
	_flash = 1.0


func _on_wall_climb_started(_entry_speed: float) -> void:
	_last_shown.erase(&"WALL CLIMB")
	notify(&"WALL CLIMB", "", true)
	_lines.boost_pulse()
	_flash = 1.0

func _on_landed(impact_speed: float) -> void:
	if _clock > 1.0 and impact_speed >= landing_min_impact:
		notify(&"LANDING")


# --- Rysowanie ------------------------------------------------------------------

func _make_font(embolden: float, slant: float, spacing: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = embolden
	font.variation_transform = Transform2D(Vector2(1, slant), Vector2(0, 1), Vector2.ZERO)
	font.spacing_glyph = spacing
	return font


func _make_canvas(painter: Callable) -> Control:
	var canvas := Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE # nie przechwytuje kliknięć
	canvas.draw.connect(painter)
	add_child(canvas)
	return canvas


## Tekst z ciemnym obrysem: czytelny na niebie i na jasnych ścianach bez panelu.
func _text(canvas: Control, font: Font, pos: Vector2, text: String, font_size: int,
		color: Color) -> float:
	canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			maxi(3, font_size / 12), Color(SHADOW, SHADOW.a * color.a))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Cyfry w komórkach o stałej szerokości, żeby liczba nie drgała.
func _number(pos: Vector2, text: String, font_size: int, color: Color) -> float:
	var cell := _font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x := pos.x
	for character in text:
		var width := cell * 0.5 if character == "." else cell
		_text(_panel, _font, Vector2(x, pos.y), character, font_size, color)
		x += width
	return x


func _state_rect(mode: StringName) -> Rect2:
	var x := 0.0
	for state in STATES:
		var width := _small_font.get_string_size(String(state),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		if state == mode:
			return Rect2(x, 142, width, 2)
		x += width + 16.0
	return Rect2()


func _draw_panel() -> void:
	var speed := _speed_tenths / 10.0
	var color := speed_colors.sample(clampf(speed / bar_max_speed, 0.0, 1.0))

	_panel.draw_texture_rect(_shade, Rect2(-48, -70, 640, PANEL_SIZE.y + 110), false)

	# Nagłówek: akcentowy znacznik i cienka linia.
	_panel.draw_rect(Rect2(0, 3, 3, 12), AMBER.lerp(ACCENT, 1.0 - _flash))
	var label_width := _text(_panel, _small_font, Vector2(11, 14), "VELOCITY", 12, DIM)
	_panel.draw_line(Vector2(22 + label_width, 10), Vector2(PANEL_SIZE.x, 10),
			Color(WHITE, 0.18), 1.0)

	var text := "%.1f" % speed if _has_player else "--"
	var end := _number(Vector2(0, 96), text, 88, color.lerp(AMBER, _flash))
	_text(_panel, _small_font, Vector2(end + 12, 94), "M/S", 18, DIM)

	# Ścięte segmenty zamiast zaokrąglonego paska.
	var filled := clampf(speed / bar_max_speed, 0.0, 1.0) * SEGMENTS
	var step := PANEL_SIZE.x / SEGMENTS
	for i in SEGMENTS:
		var x := i * step
		var points := PackedVector2Array([Vector2(x + 3, 108), Vector2(x + step + 0.5, 108),
				Vector2(x + step - 2.5, 117), Vector2(x, 117)])
		var lit := i < filled
		_panel.draw_colored_polygon(points, color if lit else Color(SHADOW, 0.45))

	var x := 0.0
	for state in STATES:
		x += _text(_panel, _small_font, Vector2(x, 136), String(state), 13,
				WHITE if state == _mode else DIM) + 16.0
	if _state_rect(_mode).size.x > 0.0:
		_panel.draw_rect(Rect2(_marker_x, 142, _marker_width, 2), ACCENT)

	_panel.draw_line(Vector2(0, 156), Vector2(PANEL_SIZE.x, 156), Color(WHITE, 0.14), 1.0)
	var vertical := "%+.1f" % (_vertical_tenths / 10.0) if _has_player else "--"
	_text(_panel, _small_font, Vector2(0, 176), "PION", 12, DIM)
	_text(_panel, _small_font, Vector2(46, 176), vertical, 14, WHITE)
	_text(_panel, _small_font, Vector2(140, 176), "MAX 3S", 12, DIM)
	_text(_panel, _small_font, Vector2(206, 176), "%.1f" % (_peak_tenths / 10.0), 14, WHITE)


func _update_notes(delta: float) -> void:
	if _notes.is_empty():
		return
	var y := 0.0
	for note in _notes:
		note["age"] += delta
		if note["y"] < 0.0:
			note["y"] = y
		# Starsze wpisy płynnie zsuwają się pod nowsze.
		note["y"] = lerpf(note["y"], y, 1.0 - exp(-16.0 * delta))
		y += 46.0 if note["strong"] else 30.0
	_notes = _notes.filter(func(n: Dictionary) -> bool: return n["age"] < notification_duration)
	_popups.queue_redraw()


func _draw_popups() -> void:
	for note in _notes:
		var age: float = note["age"]
		var enter := ease(clampf(age / 0.14, 0.0, 1.0), 0.3)
		var fade := clampf((notification_duration - age) / 0.3, 0.0, 1.0)
		var alpha := enter * fade
		var strong: bool = note["strong"]
		var origin := Vector2((1.0 - enter) * -28.0, float(note["y"]))
		var font_size := 30 if strong else 19
		var color := Color(AMBER if strong else WHITE, alpha)
		var width := _text(_popups, _font, origin + Vector2(0, 24), note["text"], font_size, color)
		if strong:
			_popups.draw_rect(Rect2(origin + Vector2(0, 33), Vector2(width * enter, 2)), color)
			_text(_popups, _small_font, origin + Vector2(width + 14, 23), note["detail"], 14,
					Color(WHITE, alpha))


## Skala zależna od wysokości ekranu: panel w lewym dolnym rogu,
## powiadomienia obok celownika, nie na nim.
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var factor := view.y / 1080.0 * ui_scale
	var extra := _rows.size.y + 4.0 if _rows.get_child_count() > 0 else 0.0
	_panel.scale = Vector2(factor, factor)
	_panel.position = Vector2(48.0 * factor, view.y - (PANEL_SIZE.y + extra + 40.0) * factor)
	_popups.scale = Vector2(factor, factor)
	_popups.position = view * 0.5 + Vector2(130, 70) * factor
