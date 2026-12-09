class_name RiverPath
extends RefCounted

## Quelle (erstes Tile) und Mündung (letztes Tile) sind Anker: Sie ändern sich in der Simulation nie.


## Verbindet Stützpunkte zu einem lückenlosen Pfad ohne Schleifen.
## Kommt ein Tile ein zweites Mal vor, wird die Schleife dazwischen herausgeschnitten.
static func build_path(points: Array[Vector2i]) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if points.is_empty():
		return path
	var index_of := {}   # Vector2i -> Position im Pfad
	path.append(points[0])
	index_of[points[0]] = 0
	for i in range(1, points.size()):
		var line := HexMath.hex_line(points[i - 1], points[i])
		for k in range(1, line.size()):
			var pos := line[k]
			if index_of.has(pos):
				var keep: int = index_of[pos]
				for j in range(path.size() - 1, keep, -1):
					index_of.erase(path[j])
				path.resize(keep + 1)
			else:
				index_of[pos] = path.size()
				path.append(pos)
	return path


## Schreibt den Pfad in die Tiles. Der Pfad ist die Wahrheit, water_state wird daraus abgeleitet.
static func mark_water(map: MapData, tuning: SimulationTuning) -> void:
	for pos in map.river_path:
		var tile := map.get_tile(pos.x, pos.y)
		if tile != null:
			ErosionModel.make_water(tile, tuning)


## Prüft alle Regeln, die ein gültiger Pfad erfüllen muss. Leere Liste = gültig.
static func validate(map: MapData) -> PackedStringArray:
	var errors := PackedStringArray()
	var path := map.river_path
	if path.is_empty():
		errors.append("Pfad ist leer")
		return errors

	var last_row := 0
	for key: Vector2i in map.tiles:
		last_row = maxi(last_row, key.y)

	var seen := {}
	for i in path.size():
		var pos := path[i]
		if map.get_tile(pos.x, pos.y) == null:
			errors.append("Pfadtile %d liegt außerhalb der Karte: %s" % [i, pos])
		if seen.has(pos):
			errors.append("Pfadtile %d ist doppelt: %s" % [i, pos])
		seen[pos] = true
		if i > 0 and HexMath.hex_distance(path[i - 1], pos) != 1:
			errors.append("Lücke zwischen Pfadtile %d und %d: %s -> %s" % [i - 1, i, path[i - 1], pos])

	if path[0].y != 0:
		errors.append("Quelle liegt nicht in der ersten Zeile: %s" % [path[0]])
	if path[path.size() - 1].y != last_row:
		errors.append("Mündung liegt nicht in der letzten Zeile: %s" % [path[path.size() - 1]])

	for tile: Tile in map.tiles.values():
		var on_path := seen.has(Vector2i(tile.axial_q, tile.axial_r))
		var is_active := tile.water_state == Enums.WaterState.RIVER_ACTIVE
		if on_path != is_active:
			errors.append("Tile %s: Pfad und water_state widersprechen sich" % [Vector2i(tile.axial_q, tile.axial_r)])
			if errors.size() >= 20:
				break
	return errors

## Position -> Index im Pfad
static func index_map(path: Array[Vector2i]) -> Dictionary:
	var result := {}
	for i in path.size():
		result[path[i]] = i
	return result


## Ersetzt das Pfadtile an index durch x (ein Landtile neben diesem Tile) und füllt Lücken zu den
## Nachbarn im Pfad mit je einem Tile. Quelle und Mündung bleiben unangetastet, das alte Tile wird frei.
## Gibt den neuen Pfad zurück, oder ein leeres Array, wenn der Zug nicht möglich ist.
static func replace_tile(map: MapData, path: Array[Vector2i], index: int, x: Vector2i) -> Array[Vector2i]:
	var rejected: Array[Vector2i] = []
	if index <= 0 or index >= path.size() - 1:
		return rejected
	if map.get_tile(x.x, x.y) == null:
		return rejected
	var on_path := index_map(path)
	if on_path.has(x) or HexMath.hex_distance(path[index], x) != 1:
		return rejected

	var old := path[index]
	var before: Array[Vector2i] = []
	var after: Array[Vector2i] = []
	if not _connect(map, path[index - 1], x, old, on_path, before):
		return rejected
	if not _connect(map, x, path[index + 1], old, on_path, after):
		return rejected

	var result: Array[Vector2i] = []
	for i in range(index):
		result.append(path[i])
	for pos in before:
		result.append(pos)
	result.append(x)
	for pos in after:
		result.append(pos)
	for i in range(index + 1, path.size()):
		result.append(path[i])
	if not is_simple_chain(map, result):
		return rejected
	return result


## Verbindet a und b. Sind beide Nachbarn, ist nichts nötig. Bei Abstand 2 gibt es höchstens ein
## passendes Verbindungstile (das zweite gemeinsame Nachbartile ist das ersetzte).
static func _connect(map: MapData, a: Vector2i, b: Vector2i, old: Vector2i, blocked: Dictionary, out: Array[Vector2i]) -> bool:
	var distance := HexMath.hex_distance(a, b)
	if distance == 1:
		return true
	if distance != 2:
		return false
	for direction in MapData.AXIAL_DIRECTIONS:
		var c: Vector2i = a + direction
		if c == old or blocked.has(c) or map.get_tile(c.x, c.y) == null:
			continue
		if HexMath.hex_distance(c, b) == 1:
			out.append(c)
			return true
	return false


## Lückenlos, ohne doppelte Tiles, alles innerhalb der Karte
static func is_simple_chain(map: MapData, path: Array[Vector2i]) -> bool:
	var seen := {}
	for i in path.size():
		var pos := path[i]
		if seen.has(pos) or map.get_tile(pos.x, pos.y) == null:
			return false
		seen[pos] = true
		if i > 0 and HexMath.hex_distance(path[i - 1], pos) != 1:
			return false
	return true
