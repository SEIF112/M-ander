class_name FloodModel
extends RefCounted


## Alle Tiles im Umkreis von radius um den Flusspfad (ohne den Pfad selbst). Land und Altarme zählen mit.
static func collect_zone(map: MapData, radius: int) -> Array[Vector2i]:
	var seen_positions := {}
	var frontier: Array[Vector2i] = []
	for path_position in map.river_path:
		seen_positions[path_position] = true
		frontier.append(path_position)

	var zone: Array[Vector2i] = []
	for ring_number in radius:
		var next_frontier: Array[Vector2i] = []
		for frontier_position in frontier:
			for direction in MapData.AXIAL_DIRECTIONS:
				var neighbor_position: Vector2i = frontier_position + direction
				if seen_positions.has(neighbor_position) or map.get_tile(neighbor_position.x, neighbor_position.y) == null:
					continue
				seen_positions[neighbor_position] = true
				next_frontier.append(neighbor_position)
				zone.append(neighbor_position)
		frontier = next_frontier
	return zone


## Preis, ein Landtile zum neuen Flussbett zu machen: weicher Boden ist billiger als harter
static func land_cost(resistance: float, tuning: SimulationTuning) -> float:
	var relative_resistance := maxf(resistance, 0.0) / maxf(tuning.flood_resistance_reference, 0.0001)
	return tuning.flood_land_cost + tuning.flood_hardness_cost * relative_resistance


## Eine Umleitung wird nur übernommen, wenn sie genug billiger ist als der aktuelle Lauf
static func should_reroute(current_cost: float, new_cost: float, tuning: SimulationTuning) -> bool:
	return new_cost + tuning.flood_min_saving <= current_cost
