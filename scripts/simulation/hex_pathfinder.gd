class_name HexPathfinder
extends RefCounted

const COST_TOLERANCE := 0.000001


## Günstigster Weg von start_position nach goal_position (Dijkstra-Verfahren...muss googeln).
## cost_by_position enthält die erlaubten Tiles, der Wert ist der Preis beim Betreten (der Start ist gratis).
## Gibt den Weg inklusive Start und Ziel zurück, oder ein leeres Array, wenn es keinen Weg gibt.
static func cheapest_path(start_position: Vector2i, goal_position: Vector2i, cost_by_position: Dictionary) -> Array[Vector2i]:
	var no_path: Array[Vector2i] = []
	if not cost_by_position.has(start_position) or not cost_by_position.has(goal_position):
		return no_path

	var best_cost_by_position := {start_position: 0.0}
	var previous_by_position := {}
	var open_positions := {start_position: true}
	var finished_positions := {}

	while not open_positions.is_empty():
		var current_position := _cheapest_open_position(open_positions, best_cost_by_position)
		if current_position == goal_position:
			break
		open_positions.erase(current_position)
		finished_positions[current_position] = true
		var current_cost: float = best_cost_by_position[current_position]

		for direction in MapData.AXIAL_DIRECTIONS:
			var neighbor_position: Vector2i = current_position + direction
			if not cost_by_position.has(neighbor_position) or finished_positions.has(neighbor_position):
				continue
			var new_cost: float = current_cost + cost_by_position[neighbor_position]
			var is_unknown := not best_cost_by_position.has(neighbor_position)
			if is_unknown or new_cost < best_cost_by_position[neighbor_position] - COST_TOLERANCE:
				best_cost_by_position[neighbor_position] = new_cost
				previous_by_position[neighbor_position] = current_position
				open_positions[neighbor_position] = true

	if goal_position != start_position and not previous_by_position.has(goal_position):
		return no_path

	var reversed_path: Array[Vector2i] = [goal_position]
	var step_position := goal_position
	while step_position != start_position:
		step_position = previous_by_position[step_position]
		reversed_path.append(step_position)
	reversed_path.reverse()
	return reversed_path


## Summe der Betretungskosten ohne das erste Tile
static func path_cost(path: Array[Vector2i], cost_by_position: Dictionary) -> float:
	var total_cost := 0.0
	for index in range(1, path.size()):
		total_cost += cost_by_position[path[index]]
	return total_cost


## Das billigste noch offene Tile, bei Gleichstand das weiter oben und links liegende (damit alles reproduzierbar bleibt)
static func _cheapest_open_position(open_positions: Dictionary, cost_by_position: Dictionary) -> Vector2i:
	var best_position := Vector2i.ZERO
	var best_cost := INF
	for open_position: Vector2i in open_positions:
		var open_cost: float = cost_by_position[open_position]
		var is_cheaper := open_cost < best_cost - COST_TOLERANCE
		var is_tie_and_earlier := absf(open_cost - best_cost) <= COST_TOLERANCE and _is_before(open_position, best_position)
		if is_cheaper or is_tie_and_earlier:
			best_position = open_position
			best_cost = open_cost
	return best_position


static func _is_before(first_position: Vector2i, second_position: Vector2i) -> bool:
	return first_position.y < second_position.y or (first_position.y == second_position.y and first_position.x < second_position.x)
