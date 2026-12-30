extends Node3D
## Duża mapa pod ruch: szerokie ulice, zaułki do odbić, dachy na różnych
## wysokościach, rampy do ślizgu i belki nad ulicami do huśtania.

const Batcher := preload("res://city/CityBatch.gd") # popraw na nazwę swojego pliku

const GRID := 7
const BLOCK := 36.0
const STREET := 20.0
const PITCH := BLOCK + STREET
const ALLEY := 7.0
const HALF := GRID * PITCH * 0.5

@export var seed_value: int = 7

var _rng := RandomNumberGenerator.new()
var _city: Batcher


func _ready() -> void:
	_rng.seed = seed_value
	_city = Batcher.new()
	var middle := GRID / 2
	for ix in GRID:
		for iz in GRID:
			var center := Vector3((ix - middle) * PITCH, 0, (iz - middle) * PITCH)
			_box("cobble", center + Vector3(0, -0.5, 0), Vector3(PITCH, 1, PITCH),
					Color(0.36, 0.36, 0.39))
			if ix == middle and iz == middle:
				_tower(center)
				continue
			match _rng.randi_range(0, 3):
				0, 1:
					_quarters(center)
				2:
					_slabs(center)
				3:
					_ramp_block(center)
	_beams()
	_walls()
	_city.commit(self)
	_place_player.call_deferred()


func _box(kind: String, center: Vector3, size: Vector3, color: Color,
		turn := Basis.IDENTITY, solid := true) -> void:
	var xform := Transform3D(turn, center)
	_city.add(kind, xform, size, color)
	if solid:
		_city.collide_box(xform, size)


## Budynek stojący na ziemi, z pasami okien.
func _building(base: Vector3, width: float, height: float, depth: float) -> void:
	var color := Color.from_hsv(_rng.randf_range(0.02, 0.12), _rng.randf_range(0.15, 0.4),
			_rng.randf_range(0.6, 0.85))
	_box("plaster", base + Vector3(0, height * 0.5, 0), Vector3(width, height, depth), color)
	var floor_y := 2.5
	while floor_y < height - 1.5:
		_box("glass", base + Vector3(0, floor_y, 0), Vector3(width + 0.1, 1.2, depth + 0.1),
				Color(0.2, 0.28, 0.36), Basis.IDENTITY, false)
		floor_y += 4.0


## Cztery budynki i skrzyżowane zaułki: odbicia i edge boosty z dachu na dach.
func _quarters(center: Vector3) -> void:
	var size := (BLOCK - ALLEY) * 0.5
	var offset := (ALLEY + size) * 0.5
	var base_height := _rng.randf_range(9.0, 18.0)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var height: float = base_height + _rng.randi_range(0, 3) * 3.0
			_building(center + Vector3(x * offset, 0, z * offset), size, height, size)


## Dwa długie bloki: korytarz do łańcuchów odbić i długie dachy do biegu.
func _slabs(center: Vector3) -> void:
	var depth := (BLOCK - ALLEY) * 0.5
	var height := _rng.randf_range(12.0, 22.0)
	var turned := _rng.randf() < 0.5
	for side in [-1.0, 1.0]:
		var offset: float = side * (ALLEY + depth) * 0.5
		var own_height: float = height + side * 2.0
		if turned:
			_building(center + Vector3(offset, 0, 0), depth, own_height, BLOCK)
		else:
			_building(center + Vector3(0, 0, offset), BLOCK, own_height, depth)


## Niski dach z rampą: rozpęd i ślizg.
func _ramp_block(center: Vector3) -> void:
	var height := 6.0
	var run := 16.0
	_building(center + Vector3(0, 0, -run * 0.5), BLOCK, height, BLOCK - run)
	var angle := atan2(height, run)
	var length := Vector2(run, height).length()
	var turn := Basis(Vector3.RIGHT, angle)
	var middle := center + Vector3(0, height * 0.5, BLOCK * 0.5 - run * 0.5)
	_box("stone", middle - turn.y * 0.25, Vector3(14, 0.5, length), Color(0.6, 0.6, 0.64), turn)


## Wysoka wieża w centrum z półkami do łapania.
func _tower(center: Vector3) -> void:
	_building(center, 14.0, 52.0, 14.0)
	for y in [13.0, 26.0, 39.0]:
		_box("stone", center + Vector3(0, y, 0), Vector3(18, 0.8, 18), Color(0.55, 0.55, 0.6))


## Belki nad ulicami, co drugie skrzyżowanie: zaczepy do huśtania.
func _beams() -> void:
	var color := Color(0.25, 0.26, 0.3)
	var height := 24.0
	var reach := STREET * 0.5 - 0.5
	for street in GRID - 1:
		var across := (street - GRID / 2) * PITCH + PITCH * 0.5
		for block in GRID:
			if (street + block) % 2 != 0:
				continue
			var along := (block - GRID / 2) * PITCH
			for flip in [false, true]:
				var turn := Basis(Vector3.UP, PI * 0.5) if flip else Basis.IDENTITY
				var middle := turn * Vector3(across, 0, along)
				_box("stone", middle + Vector3(0, height, 0), Vector3(STREET, 1, 1.5),
						color, turn)
				for side in [-1.0, 1.0]:
					_box("stone", middle + turn * Vector3(side * reach, height * 0.5, 0),
							Vector3(1, height, 1), color, turn)


func _walls() -> void:
	var color := Color(0.45, 0.42, 0.4)
	for side in [-1.0, 1.0]:
		_box("stone", Vector3(side * HALF, 15, 0), Vector3(2, 30, HALF * 2), color)
		_box("stone", Vector3(0, 15, side * HALF), Vector3(HALF * 2, 30, 2), color)


## Start na ulicy przy placu, twarzą w stronę wieży.
func _place_player() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if player == null:
		return
	player.global_position = Vector3(0, 2, PITCH * 0.5)
	player.velocity = Vector3.ZERO
	player.set_look(0.0, 0.2)
	player.reset_physics_interpolation()
