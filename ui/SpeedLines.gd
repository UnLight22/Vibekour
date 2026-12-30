extends Control
## Animowane linie prędkości przy krawędziach. Parametry ustawia HUD.

const COUNT := 72
const INNER := 0.80 # 1.0 = elipsa dotykająca krawędzi; środek zostaje czysty
const OUTER := 1.45

var minimum_speed := 10.0
var full_speed := 24.0
var max_intensity := 1.0
var opacity := 0.32
var slide_multiplier := 1.25

var intensity := 0.0
var _pulse := 0.0
var _angles := PackedFloat32Array()
var _phases := PackedFloat32Array()
var _rates := PackedFloat32Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in COUNT:
		# Równy rozkład z lekkim rozrzutem, bez zbijania się w kępy.
		_angles.append(TAU * (i + rng.randf_range(-0.4, 0.4)) / COUNT)
		_phases.append(rng.randf())
		_rates.append(rng.randf_range(1.1, 2.2))
	visible = false


func boost_pulse() -> void:
	_pulse = 0.55


func update_effect(delta: float, speed: float, sliding: bool) -> void:
	_pulse *= exp(-3.0 * delta)
	var amount := clampf(inverse_lerp(minimum_speed, full_speed, speed), 0.0, 1.0)
	if sliding:
		amount *= slide_multiplier
	# Impuls boosta działa tylko razem z prędkością.
	if speed > minimum_speed:
		amount += _pulse
	var target := minf(amount, max_intensity)
	intensity = lerpf(intensity, target, 1.0 - exp(-5.0 * delta))
	visible = intensity > 0.01
	if not visible:
		return
	for i in COUNT:
		_phases[i] = fposmod(_phases[i] + _rates[i] * (0.7 + intensity) * delta, 1.0)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var unit := size.y / 1080.0
	for i in COUNT:
		var life := _phases[i]
		var alpha := sin(PI * life) * opacity * intensity
		if alpha < 0.005:
			continue
		var ray := Vector2(cos(_angles[i]), sin(_angles[i])) * center
		var tail := center + ray * lerpf(INNER, OUTER, life)
		var head := tail + ray * (0.07 + 0.16 * intensity)
		var side := ray.orthogonal().normalized() * (0.8 + 1.8 * intensity) * unit
		# Trójkąt zwężający się w stronę środka.
		draw_primitive(
				PackedVector2Array([tail, head + side, head - side]),
				PackedColorArray([Color(1, 1, 1, 0), Color(0.9, 0.96, 1.0, alpha),
						Color(0.9, 0.96, 1.0, alpha)]),
				PackedVector2Array())
