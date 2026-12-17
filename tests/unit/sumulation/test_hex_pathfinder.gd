extends TestBase
class_name TestHexPathfinder

func _init():
	_name = "Hex pathfinder"


func run() -> void:
	test_prefers_cheap_detour()
	test_straight_corridor()
	test_special_cases()
	test_random_costs()


func _is_simple_chain(path: Array[Vector2i]) -> bool:
	var seen_positions := {}
	for index in path.size():
		if seen_positions.has(path[index]):
			return false
		seen_positions[path[index]] = true
		if index > 0 and HexMath.hex_distance(path[index - 1], path[index]) != 1:
			return false
	return true


func _detour_costs(direct_cost: float, detour_cost: float) -> Dictionary:
	var cost_by_position := {}
	cost_by_position[Vector2i(0, 0)] = 1.0
	cost_by_position[Vector2i(4, 0)] = 1.0
	for direct_column in [1, 2, 3]:
		cost_by_position[Vector2i(direct_column, 0)] = direct_cost
	for detour_position in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]:
		cost_by_position[detour_position] = detour_cost
	return cost_by_position


func test_prefers_cheap_detour() -> void:
	var cheap_detour := _detour_costs(5.0, 1.0)
	var path := HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(4, 0), cheap_detour)
	assert_equal(path.size(), 6, "With an expensive direct route the path takes the longer, cheaper detour")
	assert_equal(path.has(Vector2i(2, 0)), false, "The expensive direct tiles are avoided")
	assert_equal(is_equal_approx(HexPathfinder.path_cost(path, cheap_detour), 5.0), true, "The path costs 5")
	assert_equal(_is_simple_chain(path), true, "The path is gap-free and unique")

	var expensive_detour := _detour_costs(5.0, 9.0)
	var direct_path := HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(4, 0), expensive_detour)
	assert_equal(direct_path.size(), 5, "With an even more expensive detour the direct route wins")
	assert_equal(direct_path.has(Vector2i(2, 0)), true, "The direct route uses the middle tile")


func test_straight_corridor() -> void:
	var cost_by_position := {}
	for column_index in 6:
		cost_by_position[Vector2i(column_index, 0)] = 1.0
	var path := HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(5, 0), cost_by_position)
	assert_equal(path.size(), 6, "A corridor gives exactly its tiles")
	assert_equal(path[0], Vector2i(0, 0), "The path starts at the start")
	assert_equal(path[5], Vector2i(5, 0), "The path ends at the goal")


func test_special_cases() -> void:
	var cost_by_position := {Vector2i(0, 0): 1.0, Vector2i(5, 0): 1.0}
	assert_equal(HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(5, 0), cost_by_position).is_empty(), true, "Disconnected tiles give no path")
	assert_equal(HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(9, 9), cost_by_position).is_empty(), true, "A goal outside the allowed tiles gives no path")
	assert_equal(HexPathfinder.cheapest_path(Vector2i(9, 9), Vector2i(0, 0), cost_by_position).is_empty(), true, "A start outside the allowed tiles gives no path")
	assert_equal(HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(0, 0), cost_by_position).size(), 1, "Start equal to goal gives a path of one tile")


func test_random_costs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var always_valid := true
	var never_worse_than_straight := true
	var straight_path: Array[Vector2i] = []
	for column_index in 8:
		straight_path.append(Vector2i(column_index, 0))

	for round_number in 20:
		var cost_by_position := {}
		for column_index in 8:
			for row_index in 8:
				cost_by_position[Vector2i(column_index, row_index)] = rng.randf_range(1.0, 5.0)
		var path := HexPathfinder.cheapest_path(Vector2i(0, 0), Vector2i(7, 0), cost_by_position)
		if path.is_empty() or path[0] != Vector2i(0, 0) or path[path.size() - 1] != Vector2i(7, 0) or not _is_simple_chain(path):
			always_valid = false
			continue
		var found_cost := HexPathfinder.path_cost(path, cost_by_position)
		if found_cost > HexPathfinder.path_cost(straight_path, cost_by_position) + 0.0001:
			never_worse_than_straight = false
	assert_equal(always_valid, true, "Paths on random cost maps are valid chains from start to goal")
	assert_equal(never_worse_than_straight, true, "The found path is never more expensive than the straight route")
