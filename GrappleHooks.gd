extends Node
## Dwa haki. Dodaj jako dziecko węzła Player.
## hook_pull (E, kliknij): jedno szarpnięcie, lina puszcza od razu. hook_swing (LPM, trzymaj): huśtanie jak Spider-Man.
## Skok nie odpina żadnego haka.

signal pull_started
signal swing_started

enum Hook { NONE, PULL, SWING }

const Crosshair := preload("res://ui/Crosshair.gd")
const Rope := preload("res://ui/Rope.gd")

@export_group("Wspólne")
@export_flags_3d_physics var hook_mask: int = 1
@export var max_range: float = 45.0

@export_group("Asysta celowania")
## Jak daleko od celownika (w stopniach) łapie ścianę. 0 = wyłączona.
@export_range(0.0, 10.0, 0.5) var assist_angle: float = 4.5

@export_group("Szarpnięcie")
@export var yank_speed: float = 40.0
## Szarpnięcie w coś bardzo bliskiego jest tak słabe.
@export var yank_near_speed: float = 10.0
## Od tej odległości szarpnięcie ma pełną siłę.
@export var yank_full_distance: float = 18.0
## Yank nigdy nie daje więcej niż tyle.
@export var yank_max_speed: float = 200.0
@export var yank_lift: float = 0.4
@export_range(0.0, 1.0) var yank_side_keep: float = 0.5
@export var yank_cooldown: float = 0.5
@export var yank_rope_time: float = 0.18
@export var yank_fov_kick: float = 6.0
## Krawędź tyle metrów nad trafionym punktem podbije cię na dach.
@export var ledge_search_height: float = 3.0

@export_group("Huśtanie")
## Grawitacja przy opadaniu i przy wznoszeniu: szybki dół, lekka góra.
@export var swing_fall_gravity: float = 27.0
@export var swing_rise_gravity: float = 18.0
## Sterowanie WASD w trakcie huśtania.
@export var swing_control: float = 18.0
## Przyspieszenie wzdłuż lotu przy wciśniętym W.
@export var swing_boost: float = 6.0
@export var swing_max_speed: float = 36.0
## Sprężystość liny: mniej = bardziej gumowa.
@export var rope_stiffness: float = 45.0
## Tłumienie bujania na sprężynie: więcej = mniej odbijania.
@export var rope_damping: float = 5.0
@export var rope_max_stretch: float = 3.5
@export var rope_reel_speed: float = 8.0
@export var min_rope_length: float = 4.0
## Na tej wysokości nad ziemią (środek postaci) przechodzi najniższy punkt łuku.
@export var ground_clearance: float = 3.0
@export var release_boost: float = 1.1
@export var release_up: float = 3.0

var hook: Hook = Hook.NONE
## Aktualny cel pod celownikiem: {position, normal, assisted} albo {}.
var target: Dictionary = {}

var _anchor: Vector3
var _rope_length: float = 0.0
var _wanted_length: float = 0.0
var _yank_cooldown_left: float = 0.0
var _yank_rope_left: float = 0.0
var _rope: Rope

@onready var player: CharacterBody3D = get_parent()


func _ready() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	_add_action(&"hook_pull", key)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	_add_action(&"hook_swing", click)
	_rope = Rope.new()
	add_child(_rope)
	var crosshair := Crosshair.new()
	crosshair.grapple = self
	add_child(crosshair)


## Akcje dodają się same; można je przypisać inaczej w Input Map.
func _add_action(action: StringName, event: InputEvent) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	InputMap.action_add_event(action, event)


func _physics_process(delta: float) -> void:
	_yank_cooldown_left = maxf(_yank_cooldown_left - delta, 0.0)
	# Coś innego przejęło gracza: hak znika.
	if hook != Hook.NONE and player.state != player.State.EXTERNAL:
		_clear()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		target = {}
		release()
		return

	target = _find_target()

	if Input.is_action_just_pressed("hook_pull"):
		fire_pull()
	elif Input.is_action_just_pressed("hook_swing"):
		fire_swing()
	elif hook == Hook.SWING and not Input.is_action_pressed("hook_swing"):
		_release_swing()


func _process(delta: float) -> void:
	_yank_rope_left = maxf(_yank_rope_left - delta, 0.0)
	_rope.visible = hook == Hook.SWING or _yank_rope_left > 0.0
	if not _rope.visible:
		return
	var slack := 0.0
	if hook == Hook.SWING:
		slack = maxf(_rope_length - _center().distance_to(_anchor), 0.0)
	_rope.simulate(delta, _rope_origin(), _anchor, slack,
			player.get_world_3d().direct_space_state, hook_mask, [player.get_rid()])


func _rope_origin() -> Vector3:
	var camera: Camera3D = player.camera
	var side := -0.3 if hook == Hook.SWING else 0.3
	return camera.global_transform * Vector3(side, -0.3, -0.6)


# --- Celowanie -----------------------------------------------------------------

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, hook_mask, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func _aim(direction: Vector3) -> Dictionary:
	var camera: Camera3D = player.camera
	var from := camera.global_position
	return _ray(from, from + direction * max_range)


## Trafienie na wprost ma zawsze pierwszeństwo. Asysta działa tylko, gdy
## celownik w nic nie trafia, i łapie wyłącznie ściany tuż obok.
func _find_target() -> Dictionary:
	var look: Vector3 = player.get_look_direction()
	var direct := _aim(look)
	if not direct.is_empty():
		return {"position": direct.position, "normal": direct.normal, "assisted": false}

	var right := look.cross(Vector3.UP).normalized()
	var best: Dictionary = {}
	var best_distance := INF
	# Trzy pierścienie, od najbliższego celownikowi.
	for ring in [1, 2, 3]:
		var angle := deg_to_rad(assist_angle * ring / 3.0)
		if angle <= 0.0:
			break
		var tilted := look.rotated(right, angle)
		for i in 8:
			var hit := _aim(tilted.rotated(look, i * TAU / 8.0))
			if hit.is_empty() or absf(hit.normal.y) >= 0.3:
				continue
			var distance: float = player.camera.global_position.distance_to(hit.position)
			if distance < best_distance:
				best_distance = distance
				best = {"position": hit.position, "normal": hit.normal, "assisted": true}
		if not best.is_empty():
			break
	return best


func _center() -> Vector3:
	return player.collision_shape.global_position


# --- Strzał --------------------------------------------------------------------

## Jedno kliknięcie = jedna zmiana prędkości. Nic nie ciągnie cię potem.
func fire_pull() -> bool:
	if _yank_cooldown_left > 0.0:
		return false
	var hit := _find_target()
	if hit.is_empty():
		return false
	release()
	_anchor = hit.position
	var normal: Vector3 = hit.normal
	var goal := _anchor + normal * 0.6
	var ledge := false
	if absf(normal.y) < 0.3:
		var above := _anchor - normal * 0.3 + Vector3.UP * ledge_search_height
		var top := _ray(above, above + Vector3.DOWN * (ledge_search_height + 0.1))
		if not top.is_empty() and top.normal.y > 0.7:
			ledge = true
			goal.y = top.position.y + 1.2

	var to_goal := goal - _center()
	var direction := to_goal.normalized()
	# Blisko = słabo, więc nie ma wystrzeliwania.
	var strength := lerpf(yank_near_speed, yank_speed,
			clampf(to_goal.length() / yank_full_distance, 0.0, 1.0))
	var velocity: Vector3 = player.velocity
	var along := velocity.dot(direction)
	var side := velocity - direction * along
	side.y = 0.0
	var result := direction * maxf(along, strength) + side * yank_side_keep
	# Szybki lot zostaje szybki, ale prędkości się nie sumują.
	result = result.limit_length(clampf(velocity.length(), strength, yank_max_speed))
	if direction.y > -0.3:
		result.y += yank_lift
	if ledge:
		var rise := maxf(goal.y - _center().y, 0.0)
		result.y = maxf(result.y, minf(sqrt(2.0 * player.gravity * rise), 16.0))
	# Z ziemi trzeba oderwać się od podłogi, inaczej tarcie zje szarpnięcie.
	if player.is_on_floor():
		result.y = maxf(result.y, 5.0)

	player.yank(result)
	player._fov_kick_target = maxf(player._fov_kick_target, yank_fov_kick)
	_yank_cooldown_left = yank_cooldown
	_yank_rope_left = yank_rope_time
	_rope.color = Color.BLACK
	_rope.reset(_rope_origin(), _anchor)
	pull_started.emit()
	return true


func fire_swing() -> bool:
	var minimum_height := _center().y + 2.0
	# To, w co celujesz, ma pierwszeństwo, także pod tobą.
	var hit := _find_target()
	if hit.is_empty():
		# Celujesz w pustkę: próbuje trochę wyżej.
		var look: Vector3 = player.get_look_direction()
		var right := look.cross(Vector3.UP).normalized()
		for extra in [12.0, 24.0, 36.0]:
			var higher := _aim(look.rotated(right, deg_to_rad(extra)))
			if not higher.is_empty() and higher.position.y > minimum_height:
				hit = higher
				break
	if hit.is_empty():
		return false
	_anchor = hit.position
	_rope_length = _center().distance_to(_anchor)
	# Zaczep nisko albo pod tobą: lina tylko trzyma, niczego nie wciąga.
	_wanted_length = _rope_length
	if _anchor.y > minimum_height:
		_wanted_length = _rope_length * 0.95
	# Skraca linę tak, żeby łuk nie zahaczał o ziemię.
	var below := _ray(_anchor + hit.normal * 0.5, _anchor + hit.normal * 0.5 + Vector3.DOWN * 200.0)
	if _anchor.y > minimum_height and not below.is_empty():
		_wanted_length = minf(_wanted_length, _anchor.y - below.position.y - ground_clearance)
	_wanted_length = maxf(_wanted_length, min_rope_length)
	_yank_rope_left = 0.0
	_start(Hook.SWING, _move_swing, Color.BLACK)
	swing_started.emit()
	return true


func _start(new_hook: Hook, mover: Callable, color: Color) -> void:
	hook = new_hook
	_rope.color = color
	var from := _rope_origin()
	_rope.reset(from, _anchor)
	player.begin_external_movement(mover)


func release() -> void:
	if hook == Hook.NONE:
		return
	_clear()
	player.end_external_movement()


func _clear() -> void:
	hook = Hook.NONE
	_rope.visible = false


func _release_swing() -> void:
	var horizontal: Vector3 = player.get_horizontal_velocity()
	var boosted := (horizontal * release_boost).limit_length(
			maxf(swing_max_speed, horizontal.length()))
	player.velocity.x = boosted.x
	player.velocity.z = boosted.z
	if player.velocity.y > 0.0:
		player.velocity.y += release_up
	release()


# --- Ruch ----------------------------------------------------------------------

## Lina jak mocna guma: poniżej długości nie działa wcale, powyżej ciągnie sprężyście.
func _move_swing(delta: float) -> void:
	_rope_length = move_toward(_rope_length, _wanted_length, rope_reel_speed * delta)
	var velocity: Vector3 = player.velocity
	velocity.y -= (swing_fall_gravity if velocity.y < 0.0 else swing_rise_gravity) * delta
	var offset := _center() - _anchor
	var distance := offset.length()
	# Lina nigdy nie jest rozciągnięta bardziej niż limit: koniec z katapultą.
	_rope_length = maxf(_rope_length, distance - rope_max_stretch)
	var outward := offset / maxf(distance, 0.001)

	var wish: Vector3 = player._wish_dir
	velocity += wish.slide(outward) * swing_control * delta
	if Input.is_action_pressed("move_forward"):
		velocity += velocity.slide(outward).normalized() * swing_boost * delta

	var stretch := distance - _rope_length
	if stretch > 0.0:
		var radial := velocity.dot(outward)
		var pull := maxf(stretch * rope_stiffness + radial * rope_damping, 0.0)
		velocity -= outward * pull * delta
		# Twardy koniec gumy, żeby nie rozciągała się bez końca.
		if stretch > rope_max_stretch:
			velocity -= outward * maxf(velocity.dot(outward), 0.0)
	player.velocity = velocity.limit_length(swing_max_speed)
