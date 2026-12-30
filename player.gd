extends CharacterBody3D
## Kontroler FPS dla Godot 4.4+ nastawiony na zachowywanie pędu.
## Struktura: Player -> MeshInstance3D, CollisionShape3D, Head -> Camera3D

signal jumped
signal landed(impact_speed: float)
signal state_changed(previous: State, current: State)
signal edge_boosted(amount: float)
signal wall_climb_started(entry_speed: float)
signal wall_rebounded(strength: float)
signal wall_kicked(strength: float)
signal rolled(impact_speed: float)

# WALL_CLIMB i ROLL dodane na końcu, więc dotychczasowe wartości enuma się nie zmieniają.
enum State { GROUNDED, AIRBORNE, SLIDING, EXTERNAL, WALL_CLIMB, ROLL }

const REQUIRED_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"jump", &"crouch",
]

@export_group("Mysz i kamera")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0025
@export var invert_y: bool = false
@export_range(45.0, 89.0) var max_pitch_degrees: float = 89.0
## true: wartości FOV są poziome. false: pionowe (domyślne w Godocie, szerszy obraz).
@export var horizontal_fov: bool = true
@export_range(60.0, 120.0) var base_fov: float = 85.0
@export_range(60.0, 120.0) var sprint_fov: float = 91.0
@export_range(60.0, 125.0) var slide_fov: float = 96.0
@export_range(0.0, 10.0) var edge_boost_fov_impulse: float = 5.0
## Prędkość, przy której FOV w powietrzu i z pędem dochodzi do slide_fov.
@export var fov_full_speed: float = 22.0
@export var fov_smoothing: float = 6.0
## Twardy limit, także z impulsem.
@export_range(60.0, 130.0) var max_fov: float = 102.0

@export_group("Ruch po ziemi")
## Prędkość bez pędu.
@export var walk_speed: float = 5.5
@export var crouch_speed: float = 2.8
@export var ground_acceleration: float = 60.0
@export var ground_deceleration: float = 50.0
## Jak szybko ziemia wytraca nadmiar pędu (np. po lądowaniu z dużą prędkością).
@export var overspeed_deceleration: float = 25.0

@export_group("Pęd")
## Prędkość biegu przy pełnym pasku.
@export var momentum_top_speed: float = 11.0
## Sekundy biegu po ziemi od zera do pełnego pędu.
@export var momentum_build_time: float = 4.0
## Ile paska dodaje udany edge boost.
@export_range(0.0, 1.0) var momentum_edge_bonus: float = 0.25
## Poniżej tej prędkości na ziemi liczysz się jako zatrzymany.
@export var momentum_stop_speed: float = 1.5

@export_group("Powietrze")
@export var air_acceleration: float = 18.0
## Hamowanie bez wciśniętych klawiszy. 0 = pełne zachowanie pędu.
@export var air_drag: float = 0.5
## Bezpiecznik: nic nie rozpędzi w poziomie ponad tę prędkość.
@export var max_horizontal_speed: float = 45.0

@export_group("Skok i grawitacja")
@export var jump_velocity: float = 8.0
@export var gravity: float = 22.0
@export var fall_gravity_multiplier: float = 1.35
@export var max_fall_speed: float = 55.0
## Mnożnik prędkości pionowej po wczesnym puszczeniu skoku (mniej = niższy skok).
@export_range(0.1, 1.0) var jump_cut_multiplier: float = 0.5
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12

@export_group("Ślizg")
@export var slide_enabled: bool = true
## Czy lądowanie z wciśniętym Ctrl i dużą prędkością od razu zaczyna ślizg.
@export var slide_on_landing: bool = true
## O ślizgu decyduje tylko prędkość.
@export var slide_min_speed: float = 5.0
## Poniżej tej prędkości ślizg się kończy.
@export var slide_end_speed: float = 3.5
## Pełny boost przy prędkości momentum_top_speed lub większej.
@export var slide_initial_boost: float = 3.5
## Minimalny odstęp między boostami startowymi (bez niego można spamować Ctrl).
@export var slide_boost_cooldown: float = 1.2
## Limit dla boostów i zjazdu. Nie ścina od razu pędu z innych źródeł.
@export var slide_max_speed: float = 22.0
@export var slide_friction: float = 2.5
## Po tym czasie tarcie rośnie. 0 = bez limitu czasu.
@export var slide_duration: float = 1.5
@export var slide_late_friction_multiplier: float = 2.5
@export var slide_steering: float = 6.0

## Skok ze ślizgu zostawia tyle prędkości poziomej (1 = bez kary).
@export_range(0.5, 1.0, 0.01) var slide_jump_speed_multiplier: float = 0.88
## Uskok w tej odległości przed graczem = skok z krawędzi, bez kary.
@export var slide_edge_jump_distance: float = 1.0

@export_group("Przewrót")
@export var roll_enabled: bool = true
## Minimalna prędkość upadku. 10.5 m/s to ok. 2 m spadania.
@export var roll_min_fall_speed: float = 10.5
## Ile przed lądowaniem można wcisnąć Ctrl.
@export var roll_buffer_time: float = 0.25
## Ile po lądowaniu można wcisnąć Ctrl.
@export var roll_late_time: float = 0.15
@export var roll_duration: float = 0.5
## Przewrót zawsze daje co najmniej tyle prędkości do przodu.
@export var roll_min_speed: float = 7.0
@export var roll_friction: float = 3.0
## Najwcześniejszy moment wyjścia w ślizg.
@export var roll_slide_exit_time: float = 0.25
@export_group("Edge boost")
@export var edge_boost_strength: float = 5.0
@export var edge_boost_max_speed: float = 45.0
## Mniejszy uskok nie liczy się jako krawędź.
@export var edge_min_drop: float = 0.7
## Wolniej niż to nie ma boosta (kucanie to 2.8 m/s).
@export var edge_min_speed: float = 2.0
## Czas, w którym boost dodawany jest płynnie.
@export var boost_apply_time: float = 0.12

## Pokazuje na ekranie, co widzi edge boost. Wyłącz po naprawie.
@export var edge_debug: bool = false

@export_group("Ściany (wspólne)")
## Maksymalne |normal.y| ściany. 0.2 to odchylenie ok. 11.5 stopnia od pionu.
@export_range(0.0, 0.5) var wall_max_normal_y: float = 0.2
## Zasięg wykrywania poza promieniem kapsuły (m).
@export var wall_contact_tolerance: float = 0.45
## Tę samą ścianę można użyć ponownie dopiero tyle metrów dalej (albo po lądowaniu).
@export var wall_reuse_distance: float = 6.0
@export_range(0.0, 8.0) var wall_camera_tilt_degrees: float = 2.5

@export_group("Wall Climb")
@export var wall_climb_enabled: bool = true
## Drugie wciśnięcie skoku w tym czasie uruchamia wspinaczkę.
@export var climb_double_tap_time: float = 0.35
## O ile stopni trzeba patrzeć w górę.
@export_range(0.0, 80.0) var climb_min_look_angle: float = 15.0
## Maksymalny kąt w poziomie między widokiem a ścianą.
@export_range(10.0, 80.0) var climb_max_yaw_angle: float = 60.0
## Minimalna prędkość w stronę ściany. 0 = działa też z miejsca.
@export var climb_min_entry_speed: float = 0.0
## Powyżej tej prędkości rozpęd dodaje wysokość.
@export var climb_scaling_start_speed: float = 6.0
## Jak długo pamiętany jest rozpęd po uderzeniu w ścianę.
@export var climb_speed_memory: float = 0.6
## Wypisuje w konsoli, dlaczego wspinaczka się nie zaczęła.
@export var climb_debug: bool = false
@export var climb_initial_up_speed: float = 5.5
## Dodatkowa prędkość w górę za każdy 1 m/s ponad minimum.
@export var climb_speed_scaling: float = 0.6
@export var climb_max_speed: float = 11.0
## Część prędkości skoku, która dokłada się na wejściu.
@export_range(0.0, 1.0) var climb_vertical_carry: float = 0.2
@export var climb_deceleration: float = 6.0
@export var climb_gravity_multiplier: float = 0.35
## Prędkość w bok, którą dają klawisze.
@export var climb_steer_speed: float = 3.0
@export var climb_steer_strength: float = 10.0
## Poniżej tej prędkości w górę wspinaczka się kończy.
@export var climb_min_up_speed: float = 1.5
## Odepchnięcie od ściany, gdy zabraknie pędu.
@export var climb_fall_push: float = 2.0
## Prędkość do przodu po minięciu górnej krawędzi.
@export var climb_ledge_forward_speed: float = 4.0

@export_group("Wall Rebound")
## Ściana bliżej niż tyle stopni od kierunku patrzenia = przód: nie ma odbicia.
@export_range(10.0, 80.0) var rebound_front_angle: float = 50.0
## Ściana bliżej niż tyle stopni od pleców = wall kick.
@export_range(10.0, 80.0) var kick_back_angle: float = 50.0
@export var wall_rebound_enabled: bool = true
@export var rebound_min_speed: float = 6.0
@export var rebound_base_strength: float = 6.0
@export var rebound_speed_scaling: float = 0.35
@export var rebound_max_strength: float = 14.0
## Część prędkości wzdłuż ściany, która zostaje.
@export_range(0.0, 1.0) var rebound_momentum_retention: float = 0.8
## Jak mocno kamera i klawisze przechylają kierunek odbicia.
@export_range(0.0, 1.0) var rebound_direction_influence: float = 0.35
@export var rebound_up_speed: float = 7.5
## Każde kolejne odbicie bez lądowania daje mniej wysokości.
@export_range(0.0, 1.0) var rebound_chain_up_multiplier: float = 0.85
## Limit prędkości poziomej po odbiciu (większy wcześniejszy pęd zostaje).
@export var rebound_max_speed: float = 22.0
@export var rebound_cooldown: float = 0.25
## Czas, w którym prędkość pozioma przechodzi w nowy kierunek.
@export var rebound_blend_time: float = 0.08
## Czas bez sterowania w powietrzu i z trybem WALL_REBOUND.
@export var rebound_state_time: float = 0.22
## Jak długo pamiętana jest prędkość sprzed uderzenia w ścianę.
@export var rebound_impact_memory: float = 0.25

@export_group("Kształt postaci")
@export var capsule_radius: float = 0.4
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.1
@export var slide_height: float = 1.0
## Odległość oczu od czubka kapsuły w pozycji stojącej.
@export var eye_offset: float = 0.15
## Wysokość oczu nad stopami.
@export var crouch_camera_height: float = 0.95
@export var slide_camera_height: float = 0.75
@export var camera_height_speed: float = 5.0
@export var crouch_transition_speed: float = 6.0

@export_group("Podłoże")
@export_range(0.0, 89.0) var max_floor_angle_degrees: float = 46.0
@export var snap_length: float = 0.3

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D

var state: State = State.AIRBORNE
## Pasek pędu, 0..1. Czyta go HUD.
var momentum: float = 0.0

var _stopped_time: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0

# Wejście z bieżącej klatki fizyki.
var _input_dir: Vector2 = Vector2.ZERO
var _wish_dir: Vector3 = Vector3.ZERO

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _jump_cuttable: bool = false

var _capsule: CapsuleShape3D
var _capsule_mesh: CapsuleMesh
var _current_height: float = 0.0
var _feet_offset: float = 0.0
var _crouching: bool = false

var _eye_height: float = 0.0
var _smoothed_fov: float = 0.0
var _fov_kick: float = 0.0
var _fov_kick_target: float = 0.0

const EDGE_WINDOW := 0.6
var _slide_time: float = 0.0
var _slide_boost_timer: float = 0.0
var _edge_window: float = 0.0
var _edge_used: bool = false
var _debug_label: Label
var _debug_slide: String = "jeszcze nie było"
var _debug_result: String = "nic"
var _boost_remaining: float = 0.0
var _boost_rate: float = 0.0
var _boost_cap: float = 0.0

var _climb_normal: Vector3 = Vector3.ZERO
var _climb_entry_speed: float = 0.0
var _climb_entry_velocity: Vector3 = Vector3.ZERO
var _impact_velocity: Vector3 = Vector3.ZERO
var _impact_timer: float = 0.0
var _impact_normal: Vector3 = Vector3.ZERO
var _tap_timer: float = 0.0
var _climb_request_timer: float = 0.0
var _rebound_target: Vector3 = Vector3.ZERO
var _rebound_blend_rate: float = 0.0
var _rebound_blend_timer: float = 0.0
var _rebound_timer: float = 0.0
var _rebound_cooldown_timer: float = 0.0
var _rebound_chain: int = 0
# Ostatnio użyte ściany: {normal, point}. Pusty słownik = brak.
var _last_climb_wall: Dictionary = {}
var _last_rebound_wall: Dictionary = {}
var _tilt_kick: float = 0.0

var _roll_press_timer: float = 0.0
var _roll_late_timer: float = 0.0
var _roll_impact: float = 0.0
var _roll_time: float = 0.0
var _roll_slide_queued: bool = false

var _external_mover: Callable
var _pending_acceleration: Vector3 = Vector3.ZERO


func _ready() -> void:
	for action in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			push_error("Brak akcji w Input Map: %s" % action)

	floor_max_angle = deg_to_rad(max_floor_angle_degrees)
	floor_snap_length = snap_length
	floor_stop_on_slope = true
	add_to_group(&"player") # po tym HUD znajduje gracza

	# Ciało obraca się wyłącznie wokół osi Y.
	_yaw = global_rotation.y
	global_rotation = Vector3(0.0, _yaw, 0.0)

	_setup_shape()
	_setup_camera()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Ruchu myszy NIE mnożymy przez delta: to już jest przesunięcie, nie prędkość.
		var motion: Vector2 = event.screen_relative * mouse_sensitivity
		var y_sign := -1.0 if invert_y else 1.0
		set_look(_yaw - motion.x, _pitch - motion.y * y_sign)


func _process(delta: float) -> void:
	_update_eye_height(delta)
	_update_camera_transform()
	_update_fov(delta)
	_update_camera_tilt(delta)


func _physics_process(delta: float) -> void:
	_read_input()
	_update_timers(delta)
	_update_crouch(delta)

	var was_on_floor := is_on_floor()
	_try_wall_climb() # przed odbiciem: podwójne wciśnięcie ma pierwszeństwo
	_try_wall_rebound() # przed skokiem: zużywa bufor, więc nie będzie obu naraz
	_try_jump()
	_update_state()

	match state:
		State.GROUNDED:
			_move_ground(delta)
		State.AIRBORNE:
			_move_air(delta)
		State.SLIDING:
			_move_slide(delta)
		State.EXTERNAL:
			_move_external(delta)
		State.WALL_CLIMB:
			_move_wall_climb(delta)
		State.ROLL:
			_move_roll(delta)

	_apply_boost(delta)
	velocity += _pending_acceleration * delta
	_pending_acceleration = Vector3.ZERO

	# Grawitacja w dwóch połówkach: wysokość skoku prawie nie zależy od liczby ticków.
	var uses_gravity := state == State.AIRBORNE or state == State.SLIDING \
			or state == State.ROLL
	# velocity.y > 0: klatka wybicia, gdy is_on_floor() jest jeszcze prawdziwe.
	if uses_gravity and (not is_on_floor() or velocity.y > 0.0):
		apply_gravity(delta * 0.5)

	_set_horizontal_velocity(get_horizontal_velocity().limit_length(max_horizontal_speed))
	velocity.y = minf(velocity.y, max_horizontal_speed * 0.6)

	var fall_speed := maxf(-velocity.y, 0.0)
	var velocity_before_move := velocity
	move_and_slide()

	if uses_gravity and not is_on_floor():
		apply_gravity(delta * 0.5)
	elif state == State.WALL_CLIMB:
		velocity.y -= _climb_slowdown() * delta * 0.5

	_after_move(delta, was_on_floor, fall_speed)
	_check_wall_impact(velocity_before_move)
	_update_momentum(delta)
	if edge_debug:
		_update_edge_debug()


func _update_edge_debug() -> void:
	if _debug_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		_debug_label = Label.new()
		_debug_label.position = Vector2(20, 20)
		_debug_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		_debug_label.add_theme_constant_override(&"outline_size", 6)
		layer.add_child(_debug_label)
	if state == State.SLIDING:
		_debug_slide = "prędkość %.1f" % get_horizontal_speed()
	_debug_label.text = ("stan: %s\nprędkość: %.1f (ślizg od %.1f)\nna podłodze: %s\n"
			+ "uskok pod środkiem: %s\nokno boosta: %.2f\nostatni ślizg: %s\nostatni boost: %s") % [
			State.keys()[state], get_horizontal_speed(), slide_min_speed, is_on_floor(),
			_is_over_drop(), maxf(_edge_window, 0.0), _debug_slide, _debug_result]


# --- Publiczne API (fundament pod haki i ODM) --------------------------------

## Natychmiastowa zmiana prędkości (odrzut, wystrzał, szarpnięcie liny).
func add_impulse(impulse: Vector3) -> void:
	if state == State.WALL_CLIMB:
		_set_state(State.AIRBORNE)
	_rebound_blend_timer = 0.0
	velocity += impulse
	if impulse.y > 0.0:
		_jump_cuttable = false
		_coyote_timer = 0.0


## Jednorazowe szarpnięcie hakiem: ustawia prędkość i od razu oddaje sterowanie.
func yank(new_velocity: Vector3) -> void:
	velocity = new_velocity
	_jump_cuttable = false
	_coyote_timer = 0.0
	_rebound_blend_timer = 0.0
	_rebound_timer = 0.0
	_boost_remaining = 0.0
	_edge_window = 0.0
	_reset_wall_memory()
	_set_state(State.AIRBORNE)


## Ciągłe przyspieszenie (gaz, wciąganie liny). Wywołuj co klatkę fizyki.
func add_acceleration(acceleration: Vector3) -> void:
	_pending_acceleration += acceleration


## Przekazuje sterowanie prędkością zewnętrznej funkcji: func(delta: float) -> void.
## move_and_slide() nadal wywołuje ten skrypt. Pęd jest zachowywany.
func begin_external_movement(mover: Callable) -> void:
	_external_mover = mover
	_jump_cuttable = false
	_coyote_timer = 0.0
	_rebound_blend_timer = 0.0
	_rebound_timer = 0.0
	_set_state(State.EXTERNAL)


func end_external_movement() -> void:
	if state != State.EXTERNAL:
		return
	_external_mover = Callable()
	_reset_wall_memory()
	_set_state(State.AIRBORNE)


func apply_gravity(delta: float) -> void:
	var multiplier := fall_gravity_multiplier if velocity.y < 0.0 else 1.0
	# Nie obcinamy prędkości już większej od limitu (np. nadanej przez linę).
	var limit := minf(velocity.y, -max_fall_speed)
	velocity.y = maxf(velocity.y - gravity * multiplier * delta, limit)


func set_look(yaw: float, pitch: float) -> void:
	var max_pitch := deg_to_rad(max_pitch_degrees)
	_yaw = wrapf(yaw, -PI, PI)
	_pitch = clampf(pitch, -max_pitch, max_pitch)
	global_rotation = Vector3(0.0, _yaw, 0.0)


## Kierunek celownika, np. do wystrzeliwania haków.
func get_look_direction() -> Vector3:
	return Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Vector3.FORWARD


func get_horizontal_velocity() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func is_crouching() -> bool:
	return _crouching


## Prędkość pozioma w m/s (z velocity).
func get_horizontal_speed() -> float:
	return get_horizontal_velocity().length()


## Jeden z: WALK, CROUCH, SLIDE, ROLL, AIRBORNE, WALL_CLIMB, WALL_REBOUND.
func get_movement_mode() -> StringName:
	if state == State.WALL_CLIMB:
		return &"WALL_CLIMB"
	if state == State.AIRBORNE and _rebound_timer > 0.0:
		return &"WALL_REBOUND"
	if state == State.SLIDING:
		return &"SLIDE"
	if state == State.ROLL:
		return &"ROLL"
	if state != State.GROUNDED:
		return &"AIRBORNE"
	if _crouching:
		return &"CROUCH"
	return &"WALK"


# --- Wejście, timery, stany --------------------------------------------------

func _read_input() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_input_dir = Vector2.ZERO
		_wish_dir = Vector3.ZERO
		return
	_input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_wish_dir = Basis(Vector3.UP, _yaw) * Vector3(_input_dir.x, 0.0, _input_dir.y)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
		if _tap_timer > 0.0:
			_climb_request_timer = 0.2
			_tap_timer = 0.0
		else:
			_tap_timer = climb_double_tap_time


func _update_timers(delta: float) -> void:
	_slide_boost_timer = maxf(_slide_boost_timer - delta, 0.0)
	_rebound_cooldown_timer = maxf(_rebound_cooldown_timer - delta, 0.0)
	_rebound_timer = maxf(_rebound_timer - delta, 0.0)
	_impact_timer = maxf(_impact_timer - delta, 0.0)
	_roll_press_timer = maxf(_roll_press_timer - delta, 0.0)
	_roll_late_timer = maxf(_roll_late_timer - delta, 0.0)
	_tap_timer = maxf(_tap_timer - delta, 0.0)
	_climb_request_timer = maxf(_climb_request_timer - delta, 0.0)
	# Ctrl wciśnięty w powietrzu tuż przed lądowaniem.
	if not is_on_floor() and _crouch_just_pressed():
		_roll_press_timer = roll_buffer_time
	if is_on_floor() and velocity.y <= 0.1:
		_coyote_timer = coyote_time
		_reset_wall_memory()


## Pęd rośnie podczas biegu po ziemi i zeruje się po zatrzymaniu.
func _update_momentum(delta: float) -> void:
	# W powietrzu, na haku i na ścianie pęd czeka bez zmian.
	if not is_on_floor() or state == State.EXTERNAL or state == State.WALL_CLIMB:
		_stopped_time = 0.0
		return
	var speed := get_horizontal_speed()
	if speed < momentum_stop_speed:
		# Krótka tolerancja, żeby zmiana kierunku nie zerowała paska.
		_stopped_time += delta
		if _stopped_time > 0.15:
			momentum = 0.0
		return
	_stopped_time = 0.0
	if speed > walk_speed * 0.8:
		momentum = minf(momentum + delta / maxf(momentum_build_time, 0.001), 1.0)


func _update_state() -> void:
	if state == State.EXTERNAL:
		return

	var grounded := is_on_floor() and velocity.y <= 0.1
	if state == State.WALL_CLIMB:
		if grounded:
			_set_state(State.GROUNDED)
		return
	if not grounded:
		_set_state(State.AIRBORNE)
		return

	var speed := get_horizontal_speed()
	var crouch_held := _is_pressed(&"crouch")
	if state == State.ROLL:
		_update_roll_exit(crouch_held)
		return
	# Spóźnione wciśnięcie: tuż po twardym lądowaniu.
	if _roll_late_timer > 0.0 and _crouch_just_pressed():
		_start_roll(_roll_impact)
		return
	if state == State.SLIDING:
		# Pod niskim sufitem ślizg trwa, nawet po puszczeniu Ctrl.
		if speed < slide_end_speed or (not crouch_held and _can_stand()):
			_set_state(State.GROUNDED)
		return

	# Start: Ctrl wciśnięty w biegu albo trzymany przy lądowaniu.
	var pressed := crouch_held and Input.is_action_just_pressed("crouch")
	var landing := slide_on_landing and crouch_held and state == State.AIRBORNE
	if slide_enabled and (pressed or landing) and speed >= slide_min_speed:
		_start_slide()
	else:
		_set_state(State.GROUNDED)


func _start_slide() -> void:
	_slide_time = 0.0
	_jump_buffer_timer = 0.0
	_set_state(State.SLIDING)
	if _slide_boost_timer <= 0.0:
		# Im szybciej wchodzisz w ślizg, tym mocniejszy boost.
		var strength := clampf(inverse_lerp(slide_min_speed, momentum_top_speed,
				get_horizontal_speed()), 0.6, 1.0)
		_queue_boost(slide_initial_boost * strength, slide_max_speed)
		_slide_boost_timer = slide_boost_cooldown


## Dodaje prędkość w kierunku ruchu, rozłożoną na boost_apply_time.
## Nigdy nie rozpędza ponad "cap". Zwraca faktycznie przyznaną wartość.
func _queue_boost(amount: float, cap: float) -> float:
	var granted := clampf(cap - get_horizontal_speed(), 0.0, amount)
	_boost_remaining = granted
	_boost_rate = granted / maxf(boost_apply_time, 0.001)
	_boost_cap = cap
	return granted


func _apply_boost(delta: float) -> void:
	if _boost_remaining <= 0.0:
		return
	var horizontal := get_horizontal_velocity()
	var speed := horizontal.length()
	# Kasuje boost tylko przy wjeżdżaniu w ścianę, nie przy otarciu o róg dachu.
	var blocked := is_on_wall() and horizontal.dot(get_wall_normal()) < -1.0
	if speed < 0.5 or blocked or state == State.EXTERNAL:
		_boost_remaining = 0.0
		return
	var step := minf(_boost_rate * delta, _boost_remaining)
	_boost_remaining -= step
	var new_speed := minf(speed + step, maxf(speed, _boost_cap))
	_set_horizontal_velocity(horizontal * (new_speed / speed))


## Krawędź = pod środkiem postaci nie ma podłoża na głębokości edge_min_drop.
func _is_over_drop() -> bool:
	var from := global_position + Vector3.UP * (_feet_offset + 0.1)
	var query := PhysicsRayQueryParameters3D.create(
			from, from + Vector3.DOWN * (edge_min_drop + 0.1), collision_mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _update_edge_boost(delta: float, was_on_floor: bool) -> void:
	# Wystarczy zejść z krawędzi ze ślizgiem albo z wciśniętym Ctrl.
	# Ślizg, który zgasł tuż przed krawędzią, też się liczy. Skok zeruje okno.
	var low := state == State.SLIDING or state == State.ROLL or _is_pressed(&"crouch")
	if low and (was_on_floor or is_on_floor()) and velocity.y <= 1.0 \
			and get_horizontal_speed() >= edge_min_speed:
		_edge_window = EDGE_WINDOW
	if _edge_window <= 0.0:
		return
	if state == State.EXTERNAL or velocity.y > 1.0:
		_edge_window = 0.0
		return
	_edge_window -= delta
	# Liczy się środek postaci za krawędzią, nawet gdy kapsuła jeszcze dotyka rogu.
	if not _is_over_drop():
		if is_on_floor():
			_edge_used = false
		return
	if _edge_used:
		return
	_edge_used = true # tylko raz na opuszczenie krawędzi
	_edge_window = 0.0
	var granted := _queue_boost(edge_boost_strength, edge_boost_max_speed)
	_debug_result = "przyznane %.1f m/s" % granted
	if granted > 0.0:
		momentum = minf(momentum + momentum_edge_bonus, 1.0)
		_fov_kick_target = edge_boost_fov_impulse * 1.25 # kompensuje wygładzanie
		edge_boosted.emit(granted)


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	var previous := state
	state = new_state
	state_changed.emit(previous, new_state)


func _is_pressed(action: StringName) -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed(action)


# --- Skok ------------------------------------------------------------------------

func _try_jump() -> void:
	if state == State.EXTERNAL or state == State.WALL_CLIMB:
		return
	# W przewrocie nie ma skoku i wciśnięcie nie zostaje zapamiętane.
	if state == State.ROLL:
		_jump_buffer_timer = 0.0
		return
	if _jump_buffer_timer <= 0.0 or _coyote_timer <= 0.0:
		return

	# Skok przerywa ślizg. Kara za pęd, chyba że to krawędź.
	# (Po zjechaniu z krawędzi stan to już AIRBORNE, więc kary nie ma.)
	if state == State.SLIDING and is_on_floor():
		if not _can_stand(): # niski sufit
			_jump_buffer_timer = 0.0
			return
		if not _is_near_edge():
			_set_horizontal_velocity(get_horizontal_velocity() * slide_jump_speed_multiplier)
			_boost_remaining = 0.0 # reszta boostu nie może zniwelować kary

	velocity.y = jump_velocity
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_jump_cuttable = true
	_edge_window = 0.0
	# Od razu w powietrze: tarcie ziemi nie zabierze pędu przy bunny hopie.
	_set_state(State.AIRBORNE)
	jumped.emit()


# --- Krawędź i przewrót ----------------------------------------------------------

func _crouch_just_pressed() -> bool:
	return _is_pressed(&"crouch") and Input.is_action_just_pressed("crouch")


## Czy tuż przed graczem (w kierunku ruchu) kończy się podłoga.
func _is_near_edge() -> bool:
	var direction := get_horizontal_velocity().normalized()
	if direction.is_zero_approx():
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * (_feet_offset + 0.6)
	var ahead := from + direction * slide_edge_jump_distance
	# Ściana przed nosem to nie krawędź.
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(
			from, ahead, collision_mask, [get_rid()])).is_empty():
		return false
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(
			ahead, ahead + Vector3.DOWN * (0.6 + edge_min_drop), collision_mask,
			[get_rid()])).is_empty()


func _start_roll(impact: float) -> void:
	var direction := get_horizontal_velocity()
	if direction.length() < 0.5:
		direction = _wish_dir
	if direction.is_zero_approx():
		direction = Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	_set_horizontal_velocity(
			direction.normalized() * maxf(get_horizontal_speed(), roll_min_speed))
	_roll_time = 0.0
	_roll_slide_queued = false
	_roll_press_timer = 0.0
	_roll_late_timer = 0.0
	_jump_buffer_timer = 0.0
	_boost_remaining = 0.0
	_set_state(State.ROLL)
	rolled.emit(impact)


func _move_roll(delta: float) -> void:
	_roll_time += delta
	var horizontal := get_horizontal_velocity()
	var speed := maxf(horizontal.length() - roll_friction * delta, 0.0)
	# Lekkie sterowanie: zmienia kierunek, nie dodaje prędkości.
	if not _wish_dir.is_zero_approx():
		horizontal += _wish_dir * slide_steering * delta
	_set_horizontal_velocity(horizontal.normalized() * speed)


## Wywoływane na ziemi podczas przewrotu.
func _update_roll_exit(crouch_held: bool) -> void:
	# Trzymany Ctrl wystarczy, żeby przewrót przeszedł w ślizg.
	_roll_slide_queued = crouch_held
	if slide_enabled and _roll_slide_queued and _roll_time >= roll_slide_exit_time:
		# Ślizg z przewrotu zawsze rusza, także po wolniejszym lądowaniu.
		var horizontal := get_horizontal_velocity()
		_set_horizontal_velocity(
				horizontal.normalized() * maxf(horizontal.length(), slide_min_speed))
		_start_slide()
	elif _roll_time >= roll_duration:
		_set_state(State.GROUNDED)


# --- Ściany: wykrywanie --------------------------------------------------------

## Promień od środka postaci w stronę ściany. Zwraca {} gdy brak pionowej ściany.
func _cast_wall(direction: Vector3, height_ratio: float) -> Dictionary:
	var from := global_position + Vector3.UP * (_feet_offset + _current_height * height_ratio)
	var to := from + direction * (capsule_radius + wall_contact_tolerance)
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not _is_wall_normal(hit.normal):
		return {}
	if hit.collider is CharacterBody3D or hit.collider is RigidBody3D:
		return {}
	return {"normal": _flat(hit.normal), "point": hit.position}


func _find_nearest_wall() -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for i in 8:
		var hit := _cast_wall(Vector3.FORWARD.rotated(Vector3.UP, _yaw + i * TAU / 8.0), 0.5)
		if hit.is_empty():
			continue
		var distance := global_position.distance_squared_to(hit.point)
		if distance < best_distance:
			best = hit
			best_distance = distance
	return best


func _is_wall_normal(normal: Vector3) -> bool:
	return absf(normal.y) <= wall_max_normal_y


func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z).normalized()


## Ta sama płaszczyzna i niedaleko poprzedniego kontaktu.
func _is_same_wall(wall: Dictionary, previous: Dictionary) -> bool:
	if previous.is_empty():
		return false
	var offset: Vector3 = wall.point - previous.point
	offset.y = 0.0
	return wall.normal.dot(previous.normal) > 0.95 \
			and absf(offset.dot(previous.normal)) < 0.5 \
			and offset.length() < wall_reuse_distance


func _reset_wall_memory() -> void:
	_last_climb_wall = {}
	_last_rebound_wall = {}
	_rebound_chain = 0


## Po move_and_slide(): pamięta prędkość sprzed uderzenia i zaczyna wspinaczkę.
func _check_wall_impact(before: Vector3) -> void:
	if state != State.AIRBORNE and state != State.GROUNDED:
		return
	var horizontal := Vector3(before.x, 0.0, before.z)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()
		var collider := collision.get_collider()
		if not _is_wall_normal(normal) \
				or collider is CharacterBody3D or collider is RigidBody3D:
			continue
		var flat_normal := _flat(normal)
		if -horizontal.dot(flat_normal) <= 2.0:
			continue
		_impact_velocity = horizontal
		_impact_normal = flat_normal
		# Dłuższe z dwóch okien: na spóźniony skok i na spóźnione odbicie.
		_impact_timer = maxf(rebound_impact_memory, climb_speed_memory)
		break


# --- Wall Climb ----------------------------------------------------------------

func _is_looking_up_at(wall: Dictionary) -> bool:
	var forward := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	return _pitch >= deg_to_rad(climb_min_look_angle) - 0.001 \
			and forward.dot(-wall.normal) >= cos(deg_to_rad(climb_max_yaw_angle))


## Prędkość w stronę ściany: bieżąca albo sprzed niedawnego uderzenia.
func _approach_velocity(wall: Dictionary) -> Vector3:
	var current := get_horizontal_velocity()
	if _impact_timer > 0.0 and -_impact_velocity.dot(wall.normal) > -current.dot(wall.normal):
		return _impact_velocity
	return current


func _try_wall_climb() -> void:
	if _climb_request_timer <= 0.0 or state != State.AIRBORNE or is_on_floor():
		return
	var wall := _find_nearest_wall()
	if wall.is_empty():
		return # prośba czeka chwilę, na wypadek gdyby ściana była tuż przed nami
	var approach := _approach_velocity(wall)
	var into := maxf(-approach.dot(wall.normal), 0.0)
	var refusal := _climb_refusal(wall, into)
	if refusal.is_empty():
		_start_wall_climb(wall, approach, into, velocity.y)
	elif climb_debug:
		print("Wall climb: ", refusal)
	_climb_request_timer = 0.0


## Pusty tekst = można się wspinać.
func _climb_refusal(wall: Dictionary, into: float) -> String:
	if not wall_climb_enabled:
		return "wyłączona (wall_climb_enabled)"
	if not _is_looking_up_at(wall):
		return "spójrz na ścianę i w górę o min. %d stopni" % roundi(climb_min_look_angle)
	if into < climb_min_entry_speed:
		return "za wolno w ścianę: %.1f < %.1f m/s" % [into, climb_min_entry_speed]
	if _is_pressed(&"crouch") or not _can_stand():
		return "kucanie albo brak miejsca nad głową"
	if _is_same_wall(wall, _last_climb_wall) or _is_same_wall(wall, _last_rebound_wall):
		return "ta ściana już użyta, najpierw wyląduj"
	# Niska przeszkoda (nic na wysokości klatki piersiowej) to nie ściana.
	if _cast_wall(-wall.normal, 0.6).is_empty():
		return "przeszkoda za niska"
	return ""


func _start_wall_climb(wall: Dictionary, horizontal: Vector3, into: float, vertical: float) -> void:
	_climb_normal = wall.normal
	_climb_entry_speed = into
	_climb_entry_velocity = horizontal
	_last_climb_wall = wall

	var up := climb_initial_up_speed + maxf(into - climb_scaling_start_speed, 0.0) * climb_speed_scaling
	up += maxf(vertical, 0.0) * climb_vertical_carry
	velocity = horizontal.slide(_climb_normal)
	velocity.y = minf(up, climb_max_speed)

	_jump_cuttable = false
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0 # skok trzeba wcisnąć świadomie, już na ścianie
	_climb_request_timer = 0.0
	_tap_timer = 0.0
	_boost_remaining = 0.0
	_edge_window = 0.0
	_set_state(State.WALL_CLIMB)
	wall_climb_started.emit(into)


func _climb_slowdown() -> float:
	return climb_deceleration + gravity * climb_gravity_multiplier


func _move_wall_climb(delta: float) -> void:
	if _wish_dir.dot(_climb_normal) > 0.5 or _is_pressed(&"crouch"):
		_end_wall_climb(climb_fall_push)
		return

	var wall := _cast_wall(-_climb_normal, 0.5)
	if wall.is_empty():
		wall = _cast_wall(-_climb_normal, 0.1) # nogi jeszcze przy ścianie (krawędź)
	if wall.is_empty():
		# Krawędź albo koniec ściany: popchnij lekko do przodu, żeby wejść na dach.
		_end_wall_climb(-climb_ledge_forward_speed)
		return

	_climb_normal = wall.normal
	if velocity.y <= climb_min_up_speed:
		_end_wall_climb(climb_fall_push)
		return

	var lateral := get_horizontal_velocity().slide(_climb_normal)
	var side := _wish_dir.slide(_climb_normal)
	if side.length() > 0.2:
		# Nie spowalnia większego pędu wziętego z podejścia pod kątem.
		var target := side.normalized() * maxf(climb_steer_speed, lateral.dot(side.normalized()))
		lateral = lateral.move_toward(target, climb_steer_strength * delta)
	else:
		lateral = lateral.move_toward(Vector3.ZERO, climb_steer_strength * 0.25 * delta)
	# Minimalny docisk, żeby nie gubić kontaktu (nie jest to "magnes").
	_set_horizontal_velocity(lateral - _climb_normal * 0.5)
	velocity.y -= _climb_slowdown() * delta * 0.5 # druga połówka po ruchu


## push > 0: od ściany. push < 0: w stronę ściany (wejście na krawędź).
func _end_wall_climb(push: float) -> void:
	var lateral := get_horizontal_velocity().slide(_climb_normal)
	_set_horizontal_velocity(lateral + _climb_normal * push)
	_set_state(State.AIRBORNE)


# --- Wall Rebound --------------------------------------------------------------

func _try_wall_rebound() -> void:
	if not wall_rebound_enabled or _jump_buffer_timer <= 0.0 \
			or _rebound_cooldown_timer > 0.0:
		return
	var climbing := state == State.WALL_CLIMB
	if not climbing:
		# Coyote jump ma pierwszeństwo; na ziemi i w ślizgu odbicia nie ma.
		if state != State.AIRBORNE or is_on_floor() or _coyote_timer > 0.0:
			return
		# Tuż nad ziemią zostaw bufor dla zwykłego bunny hopa.
		if velocity.y < 0.0 and test_move(global_transform, Vector3.DOWN * 0.35):
			var below := KinematicCollision3D.new()
			test_move(global_transform, Vector3.DOWN * 0.35, below)
			if below.get_normal().y > 0.7:
				return

	var wall := _find_rebound_wall()
	if wall.is_empty():
		return

	var incoming := get_horizontal_velocity()
	if climbing:
		incoming = _climb_entry_velocity
	elif _impact_timer > maxf(rebound_impact_memory, climb_speed_memory) - rebound_impact_memory \
			and _impact_velocity.length() > incoming.length():
		incoming = _impact_velocity
	var speed := incoming.length()
	if speed < rebound_min_speed:
		return
	_do_wall_rebound(wall, incoming, speed)


## Dodatnie = ściana przed tobą, ujemne = za plecami, około 0 = z boku.
func _wall_facing(wall: Dictionary) -> float:
	var forward := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	return forward.dot(-wall.normal)


## Najbliższa ściana z boku albo z tyłu. Ściany z przodu są pomijane.
func _find_rebound_wall() -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for i in 8:
		var hit := _cast_wall(Vector3.FORWARD.rotated(Vector3.UP, _yaw + i * TAU / 8.0), 0.5)
		if hit.is_empty() or _is_same_wall(hit, _last_rebound_wall) \
				or _wall_facing(hit) > cos(deg_to_rad(rebound_front_angle)):
			continue
		var distance := global_position.distance_squared_to(hit.point)
		if distance < best_distance:
			best = hit
			best_distance = distance
	return best


func _do_wall_rebound(wall: Dictionary, incoming: Vector3, speed: float) -> void:
	var normal: Vector3 = wall.normal
	var strength := minf(
			rebound_base_strength + speed * rebound_speed_scaling, rebound_max_strength)
	var along := incoming.slide(normal) * rebound_momentum_retention
	var target := along + normal * strength

	# Klawisze mają pierwszeństwo przed kamerą. Cel nigdy nie prowadzi w ścianę.
	var aim := _wish_dir
	if aim.is_zero_approx():
		aim = Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	aim = aim.normalized()
	if aim.dot(normal) < 0.2:
		aim = (aim.slide(normal) + normal * 0.2).normalized()
	var angle := target.signed_angle_to(aim, Vector3.UP)
	target = target.rotated(Vector3.UP, angle * rebound_direction_influence)
	var away := target.dot(normal)
	if away < strength * 0.5:
		target += normal * (strength * 0.5 - away)
	target = target.limit_length(maxf(speed, rebound_max_speed))

	# Od razu usuwamy tylko składową w ścianę; reszta przechodzi płynnie.
	var current := get_horizontal_velocity()
	if current.dot(normal) < 0.0:
		current = current.slide(normal)
		_set_horizontal_velocity(current)
	_rebound_target = target
	_rebound_blend_timer = rebound_blend_time
	_rebound_blend_rate = (target - current).length() / maxf(rebound_blend_time, 0.001)

	velocity.y = maxf(velocity.y * 0.25,
			rebound_up_speed * pow(rebound_chain_up_multiplier, _rebound_chain))
	_rebound_chain += 1
	_last_rebound_wall = wall
	_rebound_cooldown_timer = rebound_cooldown
	_rebound_timer = rebound_state_time
	_impact_timer = 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_jump_cuttable = false
	_edge_window = 0.0
	_boost_remaining = 0.0

	# Przechył w stronę od ściany i mały impuls FOV.
	var right := Basis(Vector3.UP, _yaw) * Vector3.RIGHT
	_tilt_kick = -signf(right.dot(normal)) * deg_to_rad(wall_camera_tilt_degrees)
	_fov_kick_target = maxf(_fov_kick_target, edge_boost_fov_impulse * 0.8)
	_set_state(State.AIRBORNE)
	if _wall_facing(wall) < -cos(deg_to_rad(kick_back_angle)):
		wall_kicked.emit(strength)
	else:
		wall_rebounded.emit(strength)


# --- Tryby ruchu ---------------------------------------------------------------

func _target_speed() -> float:
	if _crouching:
		return crouch_speed
	return lerpf(walk_speed, momentum_top_speed, momentum)


func _move_ground(delta: float) -> void:
	_rebound_blend_timer = 0.0
	# Na samym rogu dachu tarcie ziemi nie może zjeść edge boosta.
	if _boost_remaining > 0.0 and _is_over_drop():
		return
	var horizontal := get_horizontal_velocity()
	var target_speed := _target_speed()
	var target := _wish_dir * target_speed
	var rate := ground_deceleration if _wish_dir.is_zero_approx() else ground_acceleration
	if horizontal.length() > maxf(target_speed, walk_speed) + 0.5:
		rate = overspeed_deceleration
	horizontal = horizontal.move_toward(target, rate * delta)
	_set_horizontal_velocity(horizontal)


func _move_air(delta: float) -> void:
	# Zmienna wysokość skoku: jednorazowe przycięcie po puszczeniu przycisku.
	if _jump_cuttable:
		if velocity.y <= 0.0:
			_jump_cuttable = false
		elif not _is_pressed(&"jump"):
			velocity.y *= jump_cut_multiplier
			_jump_cuttable = false

	var horizontal := get_horizontal_velocity()
	# Odbicie: najpierw płynne przejście w nowy kierunek, potem chwila bez sterowania.
	if _rebound_blend_timer > 0.0:
		_rebound_blend_timer -= delta
		_set_horizontal_velocity(
				horizontal.move_toward(_rebound_target, _rebound_blend_rate * delta))
		return
	if _rebound_timer > 0.0:
		return

	if _wish_dir.is_zero_approx():
		horizontal = horizontal.move_toward(Vector3.ZERO, air_drag * delta)
	else:
		# Można skręcać i hamować, ale same klawisze nie rozpędzą ponad limit.
		# Pęd zdobyty wcześniej (np. hak) pozostaje.
		var limit := maxf(horizontal.length(), _target_speed() * _wish_dir.length())
		horizontal = (horizontal + _wish_dir * air_acceleration * delta).limit_length(limit)
	_set_horizontal_velocity(horizontal)


func _move_slide(delta: float) -> void:
	_slide_time += delta
	var horizontal := get_horizontal_velocity()
	var speed_before := horizontal.length()
	var friction := slide_friction
	if slide_duration > 0.0 and _slide_time > slide_duration:
		friction *= slide_late_friction_multiplier
	horizontal = horizontal.move_toward(Vector3.ZERO, friction * delta)

	# Składowa grawitacji wzdłuż zbocza: z góry przyspiesza, pod górę hamuje.
	var downhill := (Vector3.DOWN * gravity).slide(get_floor_normal())
	horizontal += Vector3(downhill.x, 0.0, downhill.z) * delta
	# Zjazd nie rozpędzi ponad limit; wcześniejszy nadmiar wytraca samo tarcie.
	horizontal = horizontal.limit_length(maxf(slide_max_speed, speed_before))

	# Sterowanie zmienia kierunek, ale nie dodaje prędkości.
	if not _wish_dir.is_zero_approx():
		var speed := horizontal.length()
		horizontal = (horizontal + _wish_dir * slide_steering * delta).limit_length(speed)
	_set_horizontal_velocity(horizontal)


func _move_external(delta: float) -> void:
	if _external_mover.is_valid():
		_external_mover.call(delta)
	else:
		end_external_movement()


func _set_horizontal_velocity(horizontal: Vector3) -> void:
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _after_move(delta: float, was_on_floor: bool, fall_speed: float) -> void:
	if is_on_floor() and not was_on_floor:
		_jump_cuttable = false
		_edge_used = false # nowe lądowanie = nowa szansa na boost
		landed.emit(fall_speed)
		if roll_enabled and fall_speed >= roll_min_fall_speed \
				and state == State.AIRBORNE:
			if _roll_press_timer > 0.0:
				_start_roll(fall_speed)
			else:
				_roll_impact = fall_speed
				_roll_late_timer = roll_late_time

	_update_edge_boost(delta, was_on_floor)

	# Timery maleją na końcu, więc przy 0 wartości nadal działa bieżąca klatka.
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	if not is_on_floor():
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)


# --- Kucanie i kształt ---------------------------------------------------------

func _setup_shape() -> void:
	stand_height = maxf(stand_height, capsule_radius * 2.0)
	crouch_height = clampf(crouch_height, capsule_radius * 2.0, stand_height)
	slide_height = clampf(slide_height, capsule_radius * 2.0, crouch_height)

	# Zapamiętujemy, gdzie są stopy w Twojej scenie.
	var old_height := stand_height
	if collision_shape.shape is CapsuleShape3D:
		old_height = (collision_shape.shape as CapsuleShape3D).height
	_feet_offset = collision_shape.position.y - old_height * 0.5

	# Własne zasoby, żeby nie modyfikować współdzielonych.
	_capsule = CapsuleShape3D.new()
	_capsule.radius = capsule_radius
	collision_shape.shape = _capsule
	collision_shape.rotation = Vector3.ZERO

	if mesh_instance.mesh == null or mesh_instance.mesh is CapsuleMesh:
		_capsule_mesh = CapsuleMesh.new()
		if mesh_instance.mesh != null:
			_capsule_mesh.material = (mesh_instance.mesh as CapsuleMesh).material
		_capsule_mesh.radius = capsule_radius
		mesh_instance.mesh = _capsule_mesh
	# W FPS własne ciało ma rzucać cień, ale nie zasłaniać widoku.
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

	_set_height(stand_height)


func _set_height(height: float) -> void:
	_current_height = height
	_capsule.height = height
	var center_y := _feet_offset + height * 0.5
	collision_shape.position = Vector3(0.0, center_y, 0.0)
	mesh_instance.position = Vector3(0.0, center_y, 0.0)
	if _capsule_mesh != null:
		_capsule_mesh.height = height


func _can_stand() -> bool:
	var missing := stand_height - _current_height
	return missing <= 0.001 or not test_move(global_transform, Vector3.UP * missing)


func _update_crouch(delta: float) -> void:
	var wants_crouch := _is_pressed(&"crouch")
	var sliding := state == State.SLIDING or state == State.ROLL # niska kapsuła
	# Wstajemy tylko, gdy nad głową jest miejsce.
	var blocked := not wants_crouch and not sliding and not _can_stand()
	_crouching = wants_crouch or blocked or sliding

	if blocked:
		return
	var target := stand_height
	if sliding:
		target = slide_height
	elif wants_crouch:
		target = crouch_height
	# Powiększanie po ślizgu tylko, gdy jest miejsce na docelową wysokość.
	if target > _current_height \
			and test_move(global_transform, Vector3.UP * (target - _current_height)):
		return
	if not is_equal_approx(_current_height, target):
		_set_height(move_toward(_current_height, target, crouch_transition_speed * delta))


# --- Kamera ---------------------------------------------------------------------

func _setup_camera() -> void:
	# Head niezależny od transformacji ciała: płynny obrót i pozycja
	# także przy włączonej interpolacji fizyki.
	head.top_level = true
	head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.transform = Transform3D.IDENTITY
	camera.keep_aspect = Camera3D.KEEP_WIDTH if horizontal_fov else Camera3D.KEEP_HEIGHT
	camera.fov = base_fov
	_smoothed_fov = base_fov
	camera.current = true
	_eye_height = stand_height - eye_offset
	_update_camera_transform()


func _update_camera_transform() -> void:
	var body := get_global_transform_interpolated()
	head.global_position = body.origin + Vector3.UP * (_feet_offset + _eye_height)
	head.global_rotation = Vector3(_pitch, _yaw, 0.0)


func _update_eye_height(delta: float) -> void:
	var target := stand_height - eye_offset
	# Przewrót działa, ale kamera go nie pokazuje (chyba że nad głową jest sufit).
	var hide_roll := state == State.ROLL and _can_stand()
	if not hide_roll:
		if state == State.SLIDING or state == State.ROLL:
			target = slide_camera_height
		elif _crouching:
			target = crouch_camera_height
	_eye_height = move_toward(_eye_height, target, camera_height_speed * delta)
	# Oczy wewnątrz kapsuły tylko wtedy, gdy jest sufit do przeniknięcia.
	if not _can_stand():
		_eye_height = minf(_eye_height, _current_height - 0.05)


func _update_fov(delta: float) -> void:
	# Na ścianie liczy się pełna prędkość, inaczej FOV opadałby w trakcie biegu w górę.
	var speed := velocity.length() if state == State.WALL_CLIMB else get_horizontal_speed()
	var target := base_fov
	if state == State.SLIDING:
		target = lerpf(base_fov, slide_fov,
				clampf(inverse_lerp(slide_end_speed, momentum_top_speed, speed), 0.0, 1.0))
	elif speed > momentum_top_speed:
		target = lerpf(sprint_fov, slide_fov,
				clampf(inverse_lerp(momentum_top_speed, fov_full_speed, speed), 0.0, 1.0))
	else:
		target = lerpf(base_fov, sprint_fov,
				clampf(inverse_lerp(walk_speed, momentum_top_speed, speed), 0.0, 1.0))

	# Wygładzanie wykładnicze, niezależne od FPS.
	_smoothed_fov = lerpf(_smoothed_fov, target, 1.0 - exp(-fov_smoothing * delta))
	# Impuls: szybkie, ale nie skokowe wejście i łagodne wygasanie.
	_fov_kick_target *= exp(-2.5 * delta)
	_fov_kick = lerpf(_fov_kick, _fov_kick_target, 1.0 - exp(-30.0 * delta))
	camera.fov = minf(_smoothed_fov + _fov_kick, max_fov)


## Lekki przechył (tylko oś Z kamery): przy odbiciu i przy sterowaniu na ścianie.
func _update_camera_tilt(delta: float) -> void:
	var target := _tilt_kick
	if state == State.WALL_CLIMB:
		var right := Basis(Vector3.UP, _yaw) * Vector3.RIGHT
		target = -get_horizontal_velocity().slide(_climb_normal).dot(right) \
				/ maxf(climb_steer_speed, 0.1) * deg_to_rad(wall_camera_tilt_degrees) * 0.5
		target = clampf(target, -deg_to_rad(wall_camera_tilt_degrees),
				deg_to_rad(wall_camera_tilt_degrees))
	_tilt_kick *= exp(-6.0 * delta)
	camera.rotation.z = lerpf(camera.rotation.z, target, 1.0 - exp(-12.0 * delta))
