@tool
extends RefCounted
## Zbiera instancje i kolizje, a na końcu tworzy po jednym MultiMeshInstance3D
## na (sektor, materiał) i jeden StaticBody3D na sektor.

const MASONRY := preload("res://city/masonry.gdshader")

var chunk_size: float = 64.0
var detail_distance: float = 130.0
var collision_layer: int = 1

var _instances: Dictionary = {} # [sektor, rodzaj] -> {xforms, colors}
var _colliders: Dictionary = {} # sektor -> Array[[Shape3D, Transform3D]]
var _shape_cache: Dictionary = {}
var _meshes: Dictionary = {}


func _init() -> void:
	var box := BoxMesh.new()
	var prism := PrismMesh.new()
	var spire := CylinderMesh.new()
	spire.top_radius = 0.0
	spire.bottom_radius = sqrt(0.5) # podstawa 1x1 po obrocie o 45 stopni
	spire.height = 1.0
	spire.radial_segments = 4
	spire.rings = 1
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 20
	cylinder.rings = 1

	var plaster := _standard(0.95)
	var glass := _standard(0.15)
	glass.metallic = 0.4
	var roof := _masonry(Vector2(0.35, 0.28), 0.04, 0.55, 0.35)
	var stone := _masonry(Vector2(1.2, 0.6), 0.05, 0.68, 0.22)
	var cobble := _masonry(Vector2(0.55, 0.45), 0.06, 0.65, 0.3)

	_add_kind("plaster", box, plaster)
	_add_kind("detail", box, plaster)
	_add_kind("glass", box, glass)
	_add_kind("stone", box, stone)
	_add_kind("cobble", box, cobble)
	_add_kind("roof", box, roof)
	_add_kind("gable", prism, plaster)
	_add_kind("spire", spire, roof)
	_add_kind("cylinder", cylinder, plaster)


func _standard(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


func _masonry(tile: Vector2, mortar: float, mortar_shade: float, variation: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = MASONRY
	material.set_shader_parameter("tile_size", tile)
	material.set_shader_parameter("mortar", mortar)
	material.set_shader_parameter("mortar_shade", mortar_shade)
	material.set_shader_parameter("variation", variation)
	return material


func _add_kind(kind: String, mesh: PrimitiveMesh, material: Material) -> void:
	var copy: PrimitiveMesh = mesh.duplicate()
	copy.material = material
	_meshes[kind] = copy


func _sector(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / chunk_size), floori(pos.z / chunk_size))


## xform bez skali; size to rozmiar w metrach w lokalnych osiach.
func add(kind: String, xform: Transform3D, size: Vector3, color: Color) -> void:
	var key := [_sector(xform.origin), kind]
	if not _instances.has(key):
		_instances[key] = {"xforms": [], "colors": []}
	_instances[key]["xforms"].append(
			Transform3D(xform.basis * Basis.from_scale(size), xform.origin))
	_instances[key]["colors"].append(color)


func collide_box(xform: Transform3D, size: Vector3) -> void:
	var key := ["box", size.snappedf(0.01)]
	if not _shape_cache.has(key):
		var shape := BoxShape3D.new()
		shape.size = key[1]
		_shape_cache[key] = shape
	_push_collider(_shape_cache[key], xform)


func collide_cylinder(xform: Transform3D, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_push_collider(shape, xform)


## Dowolna bryła wypukła (dachy, iglice).
func collide_convex(xform: Transform3D, points: PackedVector3Array) -> void:
	var key := ["convex", points]
	if not _shape_cache.has(key):
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		_shape_cache[key] = shape
	_push_collider(_shape_cache[key], xform)


func _push_collider(shape: Shape3D, xform: Transform3D) -> void:
	var sector := _sector(xform.origin)
	if not _colliders.has(sector):
		_colliders[sector] = []
	_colliders[sector].append([shape, xform])


func commit(root: Node3D) -> Dictionary:
	var instance_count := 0
	var draw_nodes := 0
	for key in _instances:
		var kind: String = key[1]
		var xforms: Array = _instances[key]["xforms"]
		var colors: Array = _instances[key]["colors"]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = xforms.size()
		for i in xforms.size():
			multimesh.set_instance_transform(i, xforms[i])
			multimesh.set_instance_color(i, colors[i])

		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		if kind == "detail" or kind == "glass":
			# Drobne detale: bez cieni i ukrywane w oddali.
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = detail_distance + chunk_size * 0.7
		root.add_child(node)
		instance_count += xforms.size()
		draw_nodes += 1

	var collider_count := 0
	for sector in _colliders:
		var body := StaticBody3D.new()
		body.collision_layer = collision_layer
		# Shape owners zamiast tysięcy węzłów CollisionShape3D.
		for entry in _colliders[sector]:
			var owner_id := body.create_shape_owner(body)
			body.shape_owner_add_shape(owner_id, entry[0])
			body.shape_owner_set_transform(owner_id, entry[1])
			collider_count += 1
		root.add_child(body)

	return {"instances": instance_count, "multimeshes": draw_nodes, "colliders": collider_count}
