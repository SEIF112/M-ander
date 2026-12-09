class_name HexMath
extends RefCounted

#return center pixel position
static func hex_to_pixel(q: int, r: int, size: float) -> Vector2:
	var x = size * (sqrt(3.0) * q + sqrt(3.0)/2.0 * r)
	var y = size * (3.0/2.0 * r)
	var cords : Vector2 = Vector2(x,y)
	return cords 

#returns vertexes for a pointy top hexagon
static func hex_corners(center: Vector2, size: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var corners : float = 6
	for corner in corners:
		var angle = 60 * corner - 30
		var vertex = center + Vector2(
			size * cos(deg_to_rad(angle)),
			size * sin(deg_to_rad(angle))
		)
		result.append(vertex)
	
	return result

static func draw_corner_helper(vertexes: PackedVector2Array) -> PackedVector2Array:
	var drawing_list : PackedVector2Array = vertexes
	var new_vertex : Vector2 = vertexes.get(0)
	drawing_list.append(new_vertex)
	return drawing_list


@warning_ignore("integer_division")
static func hex_distance(tile_a: Vector2i, tile_b: Vector2i) -> int:
	var distance_q := tile_a.x - tile_b.x
	var distance_r := tile_a.y - tile_b.y
	return (absi(distance_q) + absi(distance_r) + absi(distance_q + distance_r)) / 2


## Alle Tiles auf der Geraden von a nach b (beide eingeschlossen), jedes ein Nachbar des vorigen
static func hex_line(tile_a: Vector2i, tile_b: Vector2i) -> Array[Vector2i]:
	var distance := hex_distance(tile_a, tile_b)
	var result: Array[Vector2i] = []
	for i in range(distance + 1):
		var t := float(i) / maxf(distance, 1.0)
		# winziger Versatz, damit das Runden an Kanten eindeutig bleibt
		result.append(axial_round(lerpf(tile_a.x, tile_b.x, t) + 1e-6, lerpf(tile_a.y, tile_b.y, t) + 2e-6))
	return result


static func axial_round(q: float, r: float) -> Vector2i:
	var s := -q - r
	var rounded_q := roundf(q)
	var rounded_r := roundf(r)
	var rounded_s := roundf(s)
	var dq := absf(rounded_q - q)
	var dr := absf(rounded_r - r)
	var ds := absf(rounded_s - s)
	if dq > dr and dq > ds:
		rounded_q = -rounded_r - rounded_s
	elif dr > ds:
		rounded_r = -rounded_q - rounded_s
	return Vector2i(int(rounded_q), int(rounded_r))
