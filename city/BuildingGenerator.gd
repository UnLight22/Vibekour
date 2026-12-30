@tool
extends RefCounted
## Buduje kamienicę z prymitywów. Układ lokalny: środek podstawy, front = +Z.

const CityBatch := preload("res://city/CityBatch.gd")

const FLOOR_HEIGHT := 2.8
const PLASTER: Array[Color] = [Color("e8dcc0"), Color("d9c29a"), Color("cfa978"),
	Color("e6e0d2"), Color("b9b3a4"), Color("c98f6f"), Color("b7bfa6")]
const STONE: Array[Color] = [Color("a39a8b"), Color("8f8a82"), Color("b4a58c")]
const ROOF: Array[Color] = [Color("a6432f"), Color("8f3526"), Color("b8553a"),
	Color("7e3b30"), Color("9c4a2c")]
const TIMBER := Color("4a3020")
const GLASS := Color("34495c")
const TRIM := Color("e9e3d3")
const SHUTTERS: Array[Color] = [Color("3f5a45"), Color("6b3a2e"), Color("3d4f63"), Color("5a4330")]


static func _at(xform: Transform3D, x: float, y: float, z: float) -> Transform3D:
	return xform * Transform3D(Basis.IDENTITY, Vector3(x, y, z))


static func build(batch: CityBatch, rng: RandomNumberGenerator, xform: Transform3D,
		width: float, depth: float, floors: int, left_end: bool, right_end: bool) -> void:
	var height := floors * FLOOR_HEIGHT + 0.3
	var stone_house := rng.randf() < 0.28
	var timbered := not stone_house and rng.randf() < 0.6
	var wall_color: Color = STONE[rng.randi() % STONE.size()] if stone_house \
			else PLASTER[rng.randi() % PLASTER.size()]
	var roof_color: Color = ROOF[rng.randi() % ROOF.size()]
	var shutter: Color = SHUTTERS[rng.randi() % SHUTTERS.size()]
	var w := width - 0.06
	var d := depth - 0.06

	# Korpus i jedna kolizja na cały budynek.
	batch.add("stone" if stone_house else "plaster",
			_at(xform, 0, height * 0.5, 0), Vector3(w, height, d), wall_color)
	batch.collide_box(_at(xform, 0, height * 0.5, 0), Vector3(w, height, d))
	# Kamienny cokół i gzyms pod dachem.
	batch.add("stone", _at(xform, 0, 0.45, 0), Vector3(w + 0.1, 0.9, d + 0.1), STONE[1])
	batch.add("plaster", _at(xform, 0, height - 0.1, 0), Vector3(w + 0.16, 0.2, d + 0.16),
			TIMBER if timbered else TRIM)

	# Elewacje: front, tył i odsłonięte szczyty rzędów.
	var faces := [[0.0, w, d * 0.5, true], [PI, w, d * 0.5, false]]
	if right_end:
		faces.append([PI / 2.0, d, w * 0.5, false])
	if left_end:
		faces.append([-PI / 2.0, d, w * 0.5, false])
	for face in faces:
		var face_xf: Transform3D = xform * Transform3D(Basis(Vector3.UP, face[0]), Vector3.ZERO)
		face_xf = _at(face_xf, 0, 0, face[2])
		_facade(batch, rng, face_xf, face[1], floors, timbered, shutter, face[3])

	# Dach: kalenica równolegle do ulicy albo szczytem do ulicy.
	var turned := width < 7.0 and rng.randf() < 0.5
	var roof_xf := _at(xform, 0, height, 0)
	var length := w
	var span := d
	if turned:
		roof_xf = roof_xf * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
		length = d
		span = w
	var rise := span * 0.5 * rng.randf_range(0.8, 1.15)
	add_roof(batch, roof_xf, length, span, rise, 0.0 if turned else 0.35,
			roof_color, wall_color)

	for i in rng.randi_range(1, 2):
		var cx := (-0.3 if i == 0 else 0.3) * length
		var cz := rng.randf_range(-0.2, 0.2) * span
		var top := rise * (1.0 - absf(cz) / (span * 0.5)) + 1.1
		var chimney := _at(roof_xf, cx, top * 0.5, cz)
		batch.add("stone", chimney, Vector3(0.6, top, 0.6), Color("8c5a48"))
		batch.add("plaster", _at(roof_xf, cx, top + 0.08, cz), Vector3(0.8, 0.16, 0.8), STONE[1])
		batch.collide_box(chimney, Vector3(0.6, top, 0.6))

	if not turned and rng.randf() < 0.35:
		_dormer(batch, roof_xf, span, rise, wall_color, roof_color)


## xform: środek wierzchu ścian. Kalenica wzdłuż lokalnej osi X.
static func add_roof(batch: CityBatch, xform: Transform3D, length: float, span: float,
		rise: float, overhang: float, color: Color, gable_color: Color) -> void:
	var half := span * 0.5
	var angle := atan2(rise, half)
	var slope := (half + overhang) / cos(angle)
	var eave_y := -overhang * tan(angle)
	var thickness := 0.18

	for side in [-1.0, 1.0]:
		var normal := Vector3(0, cos(angle), side * sin(angle))
		var middle := Vector3(0, (eave_y + rise) * 0.5, side * (half + overhang) * 0.5)
		var basis := Basis(Vector3.RIGHT, side * angle)
		batch.add("roof", xform * Transform3D(basis, middle - normal * thickness * 0.5),
				Vector3(length + 0.04, thickness, slope), color)
	batch.add("roof", _at(xform, 0, rise - 0.05, 0), Vector3(length + 0.08, 0.16, 0.3),
			color.darkened(0.25))

	# Szczyty: pryzmat obrócony tak, by trójkąt leżał na końcach dachu.
	var inner := rise - 0.12
	var turn := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, inner * 0.5, 0))
	batch.add("gable", xform * turn, Vector3(span * inner / rise, inner, length), gable_color)

	var points := PackedVector3Array()
	for x in [-length * 0.5, length * 0.5]:
		points.append(Vector3(x, eave_y, -half - overhang))
		points.append(Vector3(x, eave_y, half + overhang))
		points.append(Vector3(x, rise, 0))
	batch.collide_convex(xform, points)


static func _facade(batch: CityBatch, rng: RandomNumberGenerator, face: Transform3D,
		length: float, floors: int, timbered: bool, shutter: Color, front: bool) -> void:
	var columns := maxi(1, int((length - 0.6) / 2.1))
	var step := length / columns
	var door_column := rng.randi() % columns
	var has_shutters := rng.randf() < 0.55 and step > 1.9
	var balcony_floor := rng.randi_range(1, floors - 1) if front and floors > 2 \
			and rng.randf() < 0.22 else -1

	for level in floors:
		var y := level * FLOOR_HEIGHT + 1.55
		if timbered and level > 0:
			batch.add("detail", _at(face, 0, level * FLOOR_HEIGHT, 0.04),
					Vector3(length, 0.18, 0.08), TIMBER)
		for column in columns:
			var x := -length * 0.5 + step * (column + 0.5)
			if level == 0 and front and column == door_column:
				batch.add("detail", _at(face, x, 1.2, 0.05), Vector3(1.5, 2.4, 0.1), STONE[2])
				batch.add("detail", _at(face, x, 1.1, 0.09), Vector3(1.15, 2.2, 0.08), TIMBER)
				batch.add("detail", _at(face, x + 0.35, 1.1, 0.15), Vector3(0.1, 0.1, 0.06), Color("c2a14d"))
				continue
			batch.add("detail", _at(face, x, y, 0.04), Vector3(1.14, 1.44, 0.08),
					TIMBER if timbered else TRIM)
			batch.add("glass", _at(face, x, y, 0.07), Vector3(0.94, 1.24, 0.06), GLASS)
			batch.add("detail", _at(face, x, y, 0.11), Vector3(0.07, 1.24, 0.03), TRIM)
			batch.add("detail", _at(face, x, y + 0.2, 0.11), Vector3(0.94, 0.07, 0.03), TRIM)
			batch.add("detail", _at(face, x, y - 0.77, 0.11), Vector3(1.3, 0.1, 0.22), STONE[2])
			if has_shutters:
				for side in [-1.0, 1.0]:
					batch.add("detail", _at(face, x + side * 0.78, y, 0.05),
							Vector3(0.38, 1.34, 0.07), shutter)

		if level == balcony_floor:
			var floor_y := level * FLOOR_HEIGHT + 0.3
			var bw := minf(length - 0.8, 3.4)
			var slab := _at(face, 0, floor_y, 0.5)
			batch.add("plaster", slab, Vector3(bw, 0.18, 1.0), STONE[1])
			batch.collide_box(slab, Vector3(bw, 0.18, 1.0))
			batch.add("detail", _at(face, 0, floor_y + 1.0, 0.96), Vector3(bw, 0.08, 0.08), TIMBER)
			var posts := int(bw / 0.45) + 1
			for i in posts:
				var px := -bw * 0.5 + 0.04 + i * (bw - 0.08) / (posts - 1)
				batch.add("detail", _at(face, px, floor_y + 0.52, 0.96), Vector3(0.06, 0.95, 0.06), TIMBER)

	if not timbered:
		return
	# Słupy i zastrzały muru pruskiego (powyżej parteru).
	var frame_height := (floors - 1) * FLOOR_HEIGHT
	for i in columns + 1:
		var x := clampf(-length * 0.5 + step * i, -length * 0.5 + 0.09, length * 0.5 - 0.09)
		batch.add("detail", _at(face, x, FLOOR_HEIGHT + frame_height * 0.5, 0.035),
				Vector3(0.16, frame_height, 0.07), TIMBER)
	for level in range(1, floors):
		for side in [-1.0, 1.0]:
			var tilt := Transform3D(Basis(Vector3.BACK, side * 0.6),
					Vector3(side * (length * 0.5 - 0.5), level * FLOOR_HEIGHT + 0.55, 0.025))
			batch.add("detail", face * tilt, Vector3(0.11, 1.15, 0.05), TIMBER)


static func _dormer(batch: CityBatch, roof_xf: Transform3D, span: float, rise: float,
		wall_color: Color, roof_color: Color) -> void:
	var z := span * 0.28
	var y := rise * (1.0 - z / (span * 0.5))
	var body := _at(roof_xf, 0, y + 0.45, z)
	batch.add("plaster", body, Vector3(1.4, 1.3, 1.2), wall_color)
	batch.collide_box(body, Vector3(1.4, 1.3, 1.2))
	batch.add("glass", _at(roof_xf, 0, y + 0.55, z + 0.62), Vector3(0.8, 0.8, 0.05), GLASS)
	var top := _at(roof_xf, 0, y + 1.1, z) * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
	add_roof(batch, top, 1.45, 1.6, 0.7, 0.0, roof_color, wall_color)
