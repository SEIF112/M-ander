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
