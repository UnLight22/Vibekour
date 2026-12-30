@tool
extends Node3D
## Główny generator. Wszystko trafia do węzła "_Generated", który można
## bezpiecznie usunąć i zbudować od nowa. Nie jest zapisywany w scenie.

signal generated(stats: Dictionary)

const CityBatch := preload("res://city/CityBatch.gd")
const CityLayout := preload("res://city/CityLayout.gd")
const Building := preload("res://city/BuildingGenerator.gd")
const Landmarks := preload("res://city/LandmarkGenerator.gd")

@export_tool_button("Generuj / odśwież") var generate_button: Callable = generate
@export_tool_button("Usuń podgląd") var clear_button: Callable = clear

@export var city_seed: int = 845
@export var generate_on_start: bool = true

@export_group("Układ")
## Promień muru w metrach.
@export_range(80.0, 300.0, 5.0) var city_radius: float = 140.0
## Szansa zabudowania działki.
@export_range(0.3, 1.0, 0.01) var density: float = 0.94
@export_range(26.0, 70.0, 1.0) var block_size: float = 42.0
@export_range(7.0, 16.0, 0.5) var main_street_width: float = 10.0
@export_range(2.5, 7.0, 0.5) var side_street_width: float = 4.0
@export_range(12.0, 35.0, 1.0) var plaza_half_size: float = 18.0
@export_range(0.0, 0.4, 0.01) var square_chance: float = 0.07
@export_range(0.0, 1.0, 0.05) var tower_chance: float = 0.45

@export_group("Budynki")
@export_range(2, 10) var min_floors: int = 2
@export_range(2, 10) var max_floors: int = 6

@export_group("Mur")
@export var build_wall: bool = true
@export_range(10.0, 60.0, 1.0) var wall_height: float = 32.0
@export_range(4.0, 16.0, 0.5) var wall_thickness: float = 8.0

@export_group("Wydajność")
@export_range(32.0, 128.0, 8.0) var chunk_size: float = 64.0
## Od tej odległości znikają okna, belki i drzwi.
@export_range(50.0, 500.0, 10.0) var detail_distance: float = 140.0
@export_flags_3d_physics var collision_layer: int = 1

@export_group("Scena")
@export var generate_ground: bool = true
## Niebo i mgła. Wyłącz, jeśli scena ma własny WorldEnvironment.
@export var create_environment: bool = true
## Gracz, który po wygenerowaniu trafi na główną ulicę.
@export var player_path: NodePath

var _root: Node3D


func _ready() -> void:
	if generate_on_start:
		generate()


func _unhandled_key_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not event.is_pressed() or event.is_echo():
		return
	var key := event as InputEventKey
	if key.keycode == KEY_F9:
		generate()
	elif key.keycode == KEY_F10:
		city_seed = randi() % 1000000
		print("Nowy seed: ", city_seed)
		generate()


func clear() -> void:
	if is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = null


func get_spawn_position() -> Vector3:
	return to_global(Vector3(0.0, 1.5, plaza_half_size + 14.0))


func generate() -> void:
	clear()
	var started := Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = city_seed

	var batch := CityBatch.new()
	batch.chunk_size = chunk_size
	batch.detail_distance = detail_distance
	batch.collision_layer = collision_layer

	var layout := CityLayout.new()
	layout.rng = rng
	layout.radius = city_radius
	layout.density = density
	layout.block_size = block_size
	layout.main_street_width = main_street_width
	layout.side_street_width = side_street_width
	layout.plaza_half = plaza_half_size
	layout.wall_margin = wall_thickness * 0.5 + 5.0
	layout.square_chance = square_chance
	layout.tower_chance = tower_chance
	layout.generate()

	var low := mini(min_floors, max_floors)
	var high := maxi(min_floors, max_floors)
	for lot in layout.lots:
		var rect: Rect2 = lot["rect"]
		var yaw: float = lot["yaw"]
		var c := rect.get_center()
		var sideways := absf(sin(yaw)) > 0.5
		var width := rect.size.y if sideways else rect.size.x
		var depth := rect.size.x if sideways else rect.size.y
		# Bliżej centrum budynki są przeciętnie wyższe.
		var closeness := 1.0 - clampf(c.length() / city_radius, 0.0, 1.0)
		var t := clampf(rng.randf() * 0.75 + closeness * 0.35, 0.0, 1.0)
		var floors := roundi(lerpf(low, high, t))
		var xform := Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, 0, c.y))
		Building.build(batch, rng, xform, width, depth, floors,
				lot["left_end"], lot["right_end"])

	_build_landmarks(batch, rng, layout)
	_build_ground(batch, layout)

	_root = Node3D.new()
	_root.name = "_Generated"
	add_child(_root)
	var stats := batch.commit(_root)
	if create_environment:
		_add_environment()

	stats["buildings"] = layout.lots.size()
	stats["ms"] = Time.get_ticks_msec() - started
	print("Miasto (seed %d): %s" % [city_seed, stats])
	generated.emit(stats)
	if not Engine.is_editor_hint():
		_place_player.call_deferred()


func _build_landmarks(batch: CityBatch, rng: RandomNumberGenerator, layout: CityLayout) -> void:
	if build_wall:
		Landmarks.wall(batch, city_radius, wall_height, wall_thickness, main_street_width - 1.0)
	Landmarks.church(batch, layout.church_rect)
	var p := plaza_half_size
	Landmarks.clock_tower(batch, Vector3(p - 4.0, 0, -p + 4.0))
	Landmarks.well(batch, Vector3.ZERO)
	var canvas: Array[Color] = [Color("b5503c"), Color("3e6b7a"), Color("c49a45"), Color("567348")]
	for i in 8:
		var side := -1.0 if i < 4 else 1.0
		var pos := Vector3(side * (p - 4.0), 0, -p * 0.3 + (i % 4) * p * 0.3)
		var xf := Transform3D(Basis(Vector3.UP, -side * PI / 2.0), pos)
		Landmarks.stall(batch, xf, canvas[rng.randi() % canvas.size()])
	for square in layout.squares:
		var c := square.get_center()
		Landmarks.well(batch, Vector3(c.x, 0, c.y))
	for tower in layout.towers:
		Landmarks.watch_tower(batch, Vector3(tower.x, 0, tower.y), rng.randf_range(20.0, 28.0))


func _build_ground(batch: CityBatch, layout: CityLayout) -> void:
	var size := (city_radius + 60.0) * 2.0
	if generate_ground:
		var ground := Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0))
		batch.add("cobble", ground, Vector3(size, 1.0, size), Color("77726a"))
		batch.collide_box(ground, Vector3(size, 1.0, size))
	# Jaśniejsza nawierzchnia dróg i placu (tylko wygląd, bez kolizji).
	var length := city_radius * 2.0
	var paving := Color("938b7d")
	batch.add("cobble", Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 0)),
			Vector3(main_street_width, 0.03, length), paving)
	batch.add("cobble", Transform3D(Basis.IDENTITY, Vector3(0, -0.001, 0)),
			Vector3(length, 0.03, main_street_width), paving)
	batch.add("cobble", Transform3D(Basis.IDENTITY, Vector3(0, 0.006, 0)),
			Vector3(layout.plaza_half * 2.0, 0.03, layout.plaza_half * 2.0), Color("a39a89"))


func _add_environment() -> void:
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("b9c4cf")
	environment.fog_density = 0.0006
	environment.fog_sky_affect = 0.2
	var node := WorldEnvironment.new()
	node.environment = environment
	_root.add_child(node)


func _place_player() -> void:
	var player := get_node_or_null(player_path) as Node3D
	if player == null:
		return
	player.global_position = get_spawn_position()
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	player.reset_physics_interpolation()
