extends CanvasLayer
## Powiadomienia "+ WALL CLIMB" / "+ WALL REBOUND". Nie zmienia istniejącego HUD-u.

@export var climb_font_size: int = 26
@export var rebound_font_size: int = 34
@export var hold_time: float = 0.6
@export var fade_time: float = 0.35
## Pozycja w pionie jako część wysokości ekranu (0 = góra).
@export_range(0.0, 1.0) var screen_height: float = 0.62

var _label: Label
var _tween: Tween


func _ready() -> void:
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.anchor_right = 1.0
	_label.anchor_top = screen_height
	_label.anchor_bottom = screen_height
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.modulate.a = 0.0
	add_child(_label)
	_connect_player.call_deferred() # gracz dodaje się do grupy w swoim _ready()


func _connect_player() -> void:
	var player := get_tree().get_first_node_in_group(&"player")
	if player == null or not player.has_signal(&"wall_rebounded"):
		push_warning("wall_notifications: brak gracza w grupie 'player'")
		return
	player.wall_climb_started.connect(func(_speed: float) -> void:
		_show("+ WALL CLIMB", climb_font_size, Color(0.75, 0.9, 1.0)))
	player.wall_rebounded.connect(func(_strength: float) -> void:
		_show("+ WALL REBOUND", rebound_font_size, Color(1.0, 0.8, 0.3)))


func _show(text: String, font_size: int, color: Color) -> void:
	_label.text = text
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", color)
	_label.modulate.a = 1.0
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(hold_time)
	_tween.tween_property(_label, "modulate:a", 0.0, fade_time)
