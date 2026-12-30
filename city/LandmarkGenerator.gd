@tool
extends RefCounted
## Mur z bramami, kościół, wieże, studnie i stragany.

const CityBatch := preload("res://city/CityBatch.gd")
const Building := preload("res://city/BuildingGenerator.gd")

const WALL := Color("a8a296")
const WALL_DARK := Color("827d74")
const STONE := Color("b0a48f")
const SLATE := Color("4f5a66")
const COPPER := Color("5f8a78")
const RED := Color("96402e")
const WOOD := Color("4a3020")


static func _at(xform: Transform3D, x: float, y: float, z: float) -> Transform3D:
	return xform * Transform3D(Basis.IDENTITY, Vector3(x, y, z))


static func _solid(batch: CityBatch, kind: String, xform: Transform3D,
		size: Vector3, color: Color) -> void:
	batch.add(kind, xform, size, color)
	batch.collide_box(xform, size)


static func _spire(batch: CityBatch, xform: Transform3D, base: float,
		height: float, color: Color) -> void:
	# Siatka ostrosłupa ma podstawę o przekątnych w osiach, stąd obrót o 45 stopni.
	# Skala (lokalna) jest równa w X i Z, więc podstawa pozostaje kwadratem.
	var turned := _at(xform, 0, height * 0.5, 0) \
			* Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3.ZERO)
	batch.add("spire", turned, Vector3(base, height, base), color)
	var h := base * 0.5
	batch.collide_convex(xform, PackedVector3Array([Vector3(-h, 0, -h), Vector3(h, 0, -h),
			Vector3(h, 0, h), Vector3(-h, 0, h), Vector3(0, height, 0)]))


static func wall(batch: CityBatch, radius: float, height: float, thickness: float,
		gate_width: float) -> void:
	# Liczba segmentów podzielna przez 4: brama S (i = 0) i N (i = count / 2).
	var count := maxi(24, int(TAU * radius / 18.0 / 4.0) * 4)
	var step := TAU / count
	var length := 2.0 * (radius + thickness * 0.5) * tan(step * 0.5) + 0.05
	var gate_height := minf(12.0, height * 0.5)

	for i in count:
		var basis := Basis(Vector3.UP, i * step)
		var xf := Transform3D(basis, basis.z * radius)
		if i == 0 or i == count / 2:
			var side := (length - gate_width) * 0.5
			for s in [-1.0, 1.0]:
				var x: float = s * (gate_width + side) * 0.5
				_solid(batch, "stone", _at(xf, x, height * 0.5, 0), Vector3(side, height, thickness), WALL)
				# Wieżyczki i otwarte na oścież wrota.
				_solid(batch, "stone", _at(xf, s * (gate_width * 0.5 + 2.0), height * 0.5 + 3.0, -thickness * 0.5 - 0.5),
						Vector3(4.0, height + 6.0, 3.0), WALL_DARK)
				_spire(batch, _at(xf, s * (gate_width * 0.5 + 2.0), height + 6.0, -thickness * 0.5 - 0.5), 4.6, 6.0, RED)
				_solid(batch, "plaster", _at(xf, s * (gate_width * 0.5 - 0.25), gate_height * 0.5, 0),
						Vector3(0.4, gate_height, thickness * 0.5), WOOD)
			_solid(batch, "stone", _at(xf, 0, gate_height + (height - gate_height) * 0.5, 0),
					Vector3(gate_width, height - gate_height, thickness), WALL)
		else:
			_solid(batch, "stone", _at(xf, 0, height * 0.5, 0), Vector3(length, height, thickness), WALL)

		# Gzyms, przypora od strony miasta i blanki.
		batch.add("plaster", _at(xf, 0, height - 1.2, -thickness * 0.5 - 0.15), Vector3(length, 0.6, 0.3), WALL_DARK)
		if i != 0 and i != count / 2:
			_solid(batch, "stone", _at(xf, 0, height * 0.45, -thickness * 0.5 - 0.7),
					Vector3(2.0, height * 0.9, 1.4), WALL_DARK)
		var merlons := int(length / 3.0)
		for m in merlons:
			var x := -length * 0.5 + (m + 0.5) * length / merlons
			_solid(batch, "stone", _at(xf, x, height + 0.7, thickness * 0.5 - 0.5), Vector3(1.6, 1.4, 1.0), WALL)


static func church(batch: CityBatch, rect: Rect2) -> void:
	var c := rect.get_center()
	# Wejście od południa (+Z), od strony placu.
	var xf := Transform3D(Basis.IDENTITY, Vector3(c.x, 0, c.y))
	var nave_w := 13.0
	_solid(batch, "stone", _at(xf, 0, 7, -3), Vector3(nave_w, 14, 24), STONE)
	var roof := _at(xf, 0, 14, -3) * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
	Building.add_roof(batch, roof, 24.0, nave_w, 9.0, 0.4, SLATE, STONE)
	for side in [-1.0, 1.0]:
		for i in 5:
			var z := -13.0 + i * 5.0
			_solid(batch, "stone", _at(xf, side * (nave_w * 0.5 + 0.6), 5, z), Vector3(1.2, 10, 1.0), WALL_DARK)
			if i < 4:
				batch.add("glass", _at(xf, side * (nave_w * 0.5 + 0.03), 7, z + 2.5), Vector3(0.08, 6, 1.6), Color("3b4f7a"))
	_solid(batch, "stone", _at(xf, 0, 15, 12), Vector3(8, 30, 8), STONE)
	for y in [15.0, 25.0]:
		batch.add("glass", _at(xf, 0, y, 16.05), Vector3(1.8, 4.0, 0.1), Color("2c3444"))
		batch.add("plaster", _at(xf, 0, y + 3.0, 12), Vector3(8.6, 0.5, 8.6), WALL_DARK)
	batch.add("plaster", _at(xf, 0, 2.4, 16.05), Vector3(3.2, 4.8, 0.1), WOOD)
	_spire(batch, _at(xf, 0, 30, 12), 9.0, 18.0, COPPER)


static func clock_tower(batch: CityBatch, position: Vector3) -> void:
	var xf := Transform3D(Basis.IDENTITY, position)
	_solid(batch, "stone", _at(xf, 0, 16, 0), Vector3(6, 32, 6), STONE)
	for y in [8.0, 16.0, 24.0]:
		_solid(batch, "plaster", _at(xf, 0, y, 0), Vector3(6.8, 0.5, 6.8), WALL_DARK)
	for i in 4:
		var face := _at(xf * Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3.ZERO), 0, 28, 3.0)
		var flat := Basis(Vector3.RIGHT, PI / 2.0)
		batch.add("cylinder", face * Transform3D(flat, Vector3(0, 0, 0.05)), Vector3(4.2, 0.1, 4.2), WOOD)
		batch.add("cylinder", face * Transform3D(flat, Vector3(0, 0, 0.1)), Vector3(3.8, 0.1, 3.8), Color("efe8d0"))
		batch.add("plaster", _at(face, 0, 0.7, 0.2), Vector3(0.15, 1.5, 0.05), Color.BLACK)
		batch.add("plaster", _at(face, 0.45, 0, 0.2), Vector3(1.0, 0.18, 0.05), Color.BLACK)
	_solid(batch, "plaster", _at(xf, 0, 32.4, 0), Vector3(7.4, 0.8, 7.4), WALL_DARK)
	_spire(batch, _at(xf, 0, 32.8, 0), 7.0, 12.0, RED)


static func watch_tower(batch: CityBatch, position: Vector3, height: float) -> void:
	var xf := Transform3D(Basis.IDENTITY, position)
	_solid(batch, "stone", _at(xf, 0, height * 0.5, 0), Vector3(5, height, 5), STONE)
	_solid(batch, "plaster", _at(xf, 0, height + 0.3, 0), Vector3(6.2, 0.6, 6.2), WOOD)
	for i in 4:
		var face := xf * Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3.ZERO)
		batch.add("glass", _at(face, 0, height - 2.0, 2.53), Vector3(1.0, 1.8, 0.08), Color("2c3444"))
	_spire(batch, _at(xf, 0, height + 0.6, 0), 6.0, 8.0, RED)


static func well(batch: CityBatch, position: Vector3) -> void:
	var xf := Transform3D(Basis.IDENTITY, position)
	batch.add("cylinder", _at(xf, 0, 0.45, 0), Vector3(2.6, 0.9, 2.6), WALL)
	batch.collide_cylinder(_at(xf, 0, 0.45, 0), 1.3, 0.9)
	batch.add("cylinder", _at(xf, 0, 0.91, 0), Vector3(2.0, 0.04, 2.0), Color("2d4f63"))
	for side in [-1.0, 1.0]:
		_solid(batch, "plaster", _at(xf, side * 1.2, 1.7, 0), Vector3(0.18, 1.8, 0.18), WOOD)
	Building.add_roof(batch, _at(xf, 0, 2.6, 0), 3.0, 2.2, 0.9, 0.0, RED, WOOD)


static func stall(batch: CityBatch, xform: Transform3D, color: Color) -> void:
	_solid(batch, "plaster", _at(xform, 0, 0.5, 0), Vector3(2.6, 1.0, 1.2), WOOD)
	for x in [-1.35, 1.35]:
		for z in [-0.7, 0.7]:
			batch.add("plaster", _at(xform, x, 1.3, z), Vector3(0.1, 2.6, 0.1), WOOD)
	Building.add_roof(batch, _at(xform, 0, 2.6, 0), 3.0, 1.8, 0.6, 0.1, color, color)
