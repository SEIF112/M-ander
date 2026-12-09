class_name RiverGeometry
extends RefCounted

## Position eines Tiles in Tile-Breiten (Spalte plus halber Zeilenversatz)
static func tile_x(tile: Tile) -> float:
	return tile.axial_q + tile.axial_r / 2.0


## Mittelpunkt eines Tiles: Tile-Breite = 1, Zeilenabstand = 0.866
static func point(pos: Vector2i) -> Vector2:
	return HexMath.hex_to_pixel(pos.x, pos.y, 1.0) / sqrt(3.0)


## Glättet die Punktfolge. Pro Durchgang ist jeder Punkt der gewichtete Mittelwert (1:2:1) mit seinen
## Nachbarn, an den Enden wird gespiegelt. Das Zickzack eines geraden Flusses auf dem Hex-Raster
## verschwindet dabei schon im ersten Durchgang, gerade Linien bleiben gerade.
static func smooth(points: PackedVector2Array, passes: int) -> PackedVector2Array:
	var count := points.size()
	if count < 3:
		return points
	var current := points
	for _pass in passes:
		var result := PackedVector2Array()
		result.resize(count)
		for i in count:
			var before := current[i - 1] if i > 0 else current[1]
			var after := current[i + 1] if i < count - 1 else current[count - 2]
			result[i] = (before + 2.0 * current[i] + after) / 4.0
		current = result
	return current


## Abbiegewinkel (Sinus) pro Punkt, mit Vorzeichen.
## > 0: der Fluss biegt aus Fließrichtung nach rechts ab, < 0: nach links. Quelle und Mündung: 0.
static func curvature(points: PackedVector2Array, span: int) -> PackedFloat64Array:
	var count := points.size()
	var result := PackedFloat64Array()
	result.resize(count)
	for i in count:
		var s := mini(span, mini(i, count - 1 - i))
		if s < 1:
			continue
		var incoming := points[i] - points[i - s]
		var outgoing := points[i + s] - points[i]
		var length := incoming.length() * outgoing.length()
		if length < 0.000001:
			continue
		result[i] = clampf(incoming.cross(outgoing) / length, -1.0, 1.0)
	return result


## Krümmung auf -1..1 normiert
static func curve_strength(k: float, k_ref: float) -> float:
	return clampf(k / maxf(k_ref, 0.0001), -1.0, 1.0)


## side: -1 = links der Fließrichtung, +1 = rechts. s > 0: Fluss biegt nach rechts ab,
## das Innenufer liegt rechts, das Außenufer links. Faktor auf die Erosion.
static func erosion_weight(side: int, s: float) -> float:
	return maxf(1.0 - side * s, 0.0)


## Faktor auf die Ablagerung (nur Innenufer)
static func deposition_weight(side: int, s: float) -> float:
	return maxf(side * s, 0.0)


static func analyze(path: Array[Vector2i], passes: int, span: int, k_ref: float) -> RiverShape:
	var shape := RiverShape.new()
	shape.path = path
	shape.span = span
	var points := PackedVector2Array()
	for pos in path:
		points.append(point(pos))
	shape.smoothed = smooth(points, passes)
	var k := curvature(shape.smoothed, span)
	shape.strengths.resize(k.size())
	for i in k.size():
		shape.strengths[i] = curve_strength(k[i], k_ref)
	return shape


class RiverShape:
	var path: Array[Vector2i] = []
	var span := 2
	var smoothed := PackedVector2Array()
	var strengths := PackedFloat64Array()

	func strength_at(index: int) -> float:
		if index < 0 or index >= strengths.size():
			return 0.0
		return strengths[index]

	func tangent_at(index: int) -> Vector2:
		if smoothed.size() < 2:
			return Vector2.DOWN
		var first := maxi(index - span, 0)
		var last := mini(index + span, smoothed.size() - 1)
		return smoothed[last] - smoothed[first]

	## -1 = links der Fließrichtung, +1 = rechts, 0 = voraus oder zurück
	func side_of(index: int, pos: Vector2i) -> int:
		var tangent := tangent_at(index)
		var offset := RiverGeometry.point(pos) - RiverGeometry.point(path[index])
		if tangent.length() < 0.000001 or offset.length() < 0.000001:
			return 0
		var c := tangent.normalized().cross(offset.normalized())
		if absf(c) < 0.1:
			return 0
		return 1 if c > 0.0 else -1
