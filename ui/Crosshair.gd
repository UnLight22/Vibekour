extends CanvasLayer
## Celownik w stylu HUD. Tworzy go skrypt haków; tylko czyta jego cel.

const WHITE := Color(0.94, 0.96, 0.98)
const ACCENT := Color(0.36, 0.86, 1.0)
const AMBER := Color(1.0, 0.69, 0.15)
const SHADOW := Color(0.02, 0.03, 0.05, 0.65)

var grapple: Node

var _canvas: Control
var _marker := Vector2.ZERO
var _lock := 0.0 # 0 = brak celu, 1 = złapany
var _flash := 0.0
var _assisted := false
var _distance := 0.0


func _ready() -> void:
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_crosshair)
	add_child(_canvas)
	grapple.pull_started.connect(func() -> void: _flash = 1.0)
	grapple.swing_started.connect(func() -> void: _flash = 1.0)


func _process(delta: float) -> void:
	_canvas.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var center := get_viewport().get_visible_rect().size * 0.5
	var target: Dictionary = grapple.target
	var wanted := center
	if not target.is_empty():
		var camera: Camera3D = grapple.player.camera
		_assisted = target.assisted
		_distance = camera.global_position.distance_to(target.position)
		if _assisted and not camera.is_position_behind(target.position):
			wanted = camera.unproject_position(target.position)
	if _lock <= 0.01:
		_marker = center
	_marker = _marker.lerp(wanted, 1.0 - exp(-28.0 * delta))
	_lock = move_toward(_lock, 0.0 if target.is_empty() else 1.0, delta * 9.0)
	_flash = maxf(_flash - delta * 4.0, 0.0)
	_canvas.queue_redraw()


## Ścięta kreska z ciemnym obrysem, jak segmenty paska prędkości.
func _stroke(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	_canvas.draw_line(from, to, Color(SHADOW, SHADOW.a * color.a), width + 2.5, true)
	_canvas.draw_line(from, to, color, width, true)


func _draw_crosshair() -> void:
	var view := get_viewport().get_visible_rect().size
	var factor := view.y / 1080.0
	var center := view * 0.5

	# Stały środek: kropka i dwie ścięte kreski po bokach.
	_canvas.draw_circle(center, 3.5 * factor, SHADOW)
	_canvas.draw_circle(center, 2.0 * factor, WHITE)
	var slant := Vector2(2, -5) * factor
	for side in [-1.0, 1.0]:
		var base := center + Vector2(side * 11.0 * factor, 0)
		_stroke(base - slant * 0.7, base + slant * 0.7,
				Color(WHITE, 0.6 * (1.0 - _lock)), 2.0 * factor)

	if _lock <= 0.0:
		return
	# Znacznik blokady: cztery narożniki, które zaciskają się na celu.
	var base_color := AMBER if _assisted else ACCENT
	var color := Color(base_color.lerp(WHITE, _flash), _lock)
	var size := (lerpf(30.0, 15.0, _lock) + _flash * 8.0) * factor
	var arm := 7.0 * factor
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			var corner := _marker + Vector2(x * size, y * size)
			_stroke(corner, corner - Vector2(x * arm, 0), color, 2.0 * factor)
			_stroke(corner, corner - Vector2(x * arm * 0.4, y * arm), color, 2.0 * factor)

	var font := ThemeDB.fallback_font
	var pos := _marker + Vector2(size + 8.0 * factor, size)
	var text := "%d M" % roundi(_distance)
	var font_size := maxi(8, roundi(13.0 * factor))
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			3, Color(SHADOW, SHADOW.a * _lock))
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(WHITE, _lock))
