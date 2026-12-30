@tool
extends RefCounted
## Plan miasta na płaszczyźnie XZ (Rect2.x = X, Rect2.y = Z).
## Ćwiartki między głównymi drogami są dzielone rekurencyjnie (BSP) na kwartały,
## a każdy kwartał na działki ustawione frontem do ulicy. Działki się nie nakładają.

var radius: float
var main_street_width: float
var side_street_width: float
var block_size: float
var density: float
var plaza_half: float
var wall_margin: float
var square_chance: float
var tower_chance: float
var rng: RandomNumberGenerator

var lots: Array[Dictionary] = []   # {rect, yaw, left_end, right_end}
var squares: Array[Rect2] = []
var towers: Array[Vector2] = []
var church_rect: Rect2


func generate() -> void:
	var half_road := main_street_width * 0.5
	church_rect = Rect2(-half_road - 25.0, -plaza_half - 38.0, 22.0, 34.0)
	var length := radius - half_road
	for quadrant in [
			Rect2(-radius, -radius, length, length),
			Rect2(half_road, -radius, length, length),
			Rect2(-radius, half_road, length, length),
			Rect2(half_road, half_road, length, length)]:
		_split(quadrant)


func _split(rect: Rect2) -> void:
	var longest := maxf(rect.size.x, rect.size.y)
	if longest <= block_size:
		_fill_block(rect)
		return
	var ratio := rng.randf_range(0.38, 0.62)
	var gap := side_street_width if longest < block_size * 2.5 else side_street_width * 1.8
	if rect.size.x >= rect.size.y:
		var w := (rect.size.x - gap) * ratio
		_split(Rect2(rect.position, Vector2(w, rect.size.y)))
		_split(Rect2(rect.position.x + w + gap, rect.position.y,
				rect.size.x - gap - w, rect.size.y))
	else:
		var h := (rect.size.y - gap) * ratio
		_split(Rect2(rect.position, Vector2(rect.size.x, h)))
		_split(Rect2(rect.position.x, rect.position.y + h + gap,
				rect.size.x, rect.size.y - gap - h))


func _inside_city(rect: Rect2) -> bool:
	var limit := radius - wall_margin
	for corner in [rect.position, rect.end,
			Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y)]:
		if corner.length() > limit:
			return false
	return true


func _is_reserved(rect: Rect2) -> bool:
	var plaza := Rect2(-plaza_half, -plaza_half, plaza_half * 2.0, plaza_half * 2.0)
	return rect.intersects(plaza.grow(3.0)) or rect.intersects(church_rect.grow(2.0))


func _fill_block(block: Rect2) -> void:
	if rng.randf() < square_chance:
		if _inside_city(block) and not _is_reserved(block):
			squares.append(block)
		return

	var x0 := block.position.x
	var z0 := block.position.y
	var x1 := block.end.x
	var z1 := block.end.y
	var depth := rng.randf_range(7.0, 9.5)
	var short_side := minf(block.size.x, block.size.y)
	var along_x := block.size.x >= block.size.y

	if short_side < 14.0:
		# Jeden rząd domów przez całą głębokość.
		if along_x:
			_row(Vector2(x0, z0), Vector2.RIGHT, block.size.x, block.size.y, PI if z0 < 0.0 else 0.0)
		else:
			_row(Vector2(x0, z0), Vector2.DOWN, block.size.y, block.size.x, -PI / 2.0)
	elif short_side < depth * 2.0 + 3.0:
		# Dwa rzędy plecami do siebie.
		var d := short_side * 0.5 - 0.3
		if along_x:
			_row(Vector2(x0, z0), Vector2.RIGHT, block.size.x, d, PI)
			_row(Vector2(x0, z1 - d), Vector2.RIGHT, block.size.x, d, 0.0)
		else:
			_row(Vector2(x0, z0), Vector2.DOWN, block.size.y, d, -PI / 2.0)
			_row(Vector2(x1 - d, z0), Vector2.DOWN, block.size.y, d, PI / 2.0)
	else:
		# Zabudowa obwodowa z dziedzińcem.
		_row(Vector2(x0, z0), Vector2.RIGHT, block.size.x, depth, PI)
		_row(Vector2(x0, z1 - depth), Vector2.RIGHT, block.size.x, depth, 0.0)
		var side_length := block.size.y - depth * 2.0 - 1.0
		if side_length >= 4.5:
			_row(Vector2(x0, z0 + depth + 0.5), Vector2.DOWN, side_length, depth, -PI / 2.0)
			_row(Vector2(x1 - depth, z0 + depth + 0.5), Vector2.DOWN, side_length, depth, PI / 2.0)
		var center := block.get_center()
		var tower_rect := Rect2(center - Vector2(3, 3), Vector2(6, 6))
		if short_side > depth * 2.0 + 9.0 and rng.randf() < tower_chance \
				and _inside_city(tower_rect) and not _is_reserved(tower_rect):
			towers.append(center)


## Rząd działek wzdłuż kierunku "dir"; "depth" mierzona prostopadle.
func _row(start: Vector2, dir: Vector2, length: float, depth: float, yaw: float) -> void:
	var cursor := 0.0
	while length - cursor >= 4.5:
		var width := rng.randf_range(5.0, 9.0)
		if length - cursor - width < 5.0:
			width = length - cursor
		var size := Vector2(width, depth) if dir == Vector2.RIGHT else Vector2(depth, width)
		var rect := Rect2(start + dir * cursor, size)
		var first := cursor == 0.0
		cursor += width
		var last := length - cursor < 4.5
		if rng.randf() > density or not _inside_city(rect) or _is_reserved(rect):
			continue
		# Lewy/prawy koniec w lokalnym układzie budynku (front = +Z).
		var local_right := Vector2(cos(yaw), -sin(yaw))
		var forward_is_right := local_right.dot(dir) > 0.0
		lots.append({
			"rect": rect, "yaw": yaw,
			"left_end": first if forward_is_right else last,
			"right_end": last if forward_is_right else first,
		})
